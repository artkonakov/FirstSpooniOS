#!/usr/bin/env python3
# /// script
# requires-python = ">=3.10,<3.15"
# dependencies = ["fonttools==4.69.1", "skia-pathops==0.9.2"]
# ///
"""
Импорт общих ресурсов из Android-проекта в iOS. Руками сгенерированные файлы не править — перезапускать скрипт.

    uv run tools/import_android_assets.py ["~/Documents/Claude/FirstSpoon Android"] [--icon ~/Documents/First-spoon/assets/icon.png]

Только иконки интерфейса: uv run tools/import_android_assets.py --icons-only

Что делает:
- `app/src/main/assets/catalog.json`          → FirstSpoon/Resources/catalog.json
- `design/icon-color/products/*.svg`          → FirstSpoon/Resources/Assets.xcassets/Products/product_*.imageset (SVG)
- `res/values/strings.xml` (ru) + `res/values-en/strings.xml` (en; пока его нет — `tools/strings.en.json`)
                                               → FirstSpoon/Resources/Localizable.xcstrings (String Catalog)
  (те же ключи, что в Android; `%1$s` → `%1$@`; plurals → ключи `<name>#one|few|many|other`, в en — `#one|other`)
  Строки только для iOS — FirstSpoon/Resources/IOS.xcstrings, правится руками (в Xcode или как JSON).
- `res/font/onest.ttf`                         → FirstSpoon/Resources/Fonts/Onest.ttf
- `icons/*.svg`                              → FirstSpoon/Resources/Assets.xcassets/Icons
- иконка 1024×1024 (RN `assets/icon.png`)      → AppIcon.appiconset
"""
import json
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "FirstSpoon" / "Resources"


def main():
    args = [a for a in sys.argv[1:]]
    icons_only = "--icons-only" in args
    if icons_only:
        args.remove("--icons-only")
    recipes_only = "--recipes-only" in args
    if recipes_only:
        args.remove("--recipes-only")
    icon = None
    if "--icon" in args:
        i = args.index("--icon")
        icon = Path(args[i + 1]).expanduser()
        del args[i:i + 2]
    android = Path(args[0]).expanduser() if args else Path.home() / "Documents/Claude/FirstSpoon Android"
    main_src = android / "app/src/main"
    if icons_only and (recipes_only or icon):
        sys.exit("--icons-only нельзя сочетать с --recipes-only или --icon")
    if not icons_only:
        import_recipes(main_src)
    if recipes_only:
        keys = lambda key: key.startswith(("recipes_", "recipe_meal_", "diary_record_count#")) or key in {
            "tab_recipes", "export_summary_with_meals", "diary_records_title",
        }
        ru = read_strings(main_src / "res/values/strings.xml")
        en = read_strings(main_src / "res/values-en/strings.xml")
        write_xcstrings(APP / "Localizable.xcstrings",
                        {k: v for k, v in ru.items() if keys(k)},
                        {k: v for k, v in en.items() if keys(k)}, merge=True)
        return

    # Иконки интерфейса: залитые SVG из Android icons/ → Assets.xcassets/Icons (шаблонные, для tint).
    # Ключ — имя drawable в Android (ic_*), значение — файл SVG из icons/.
    ui_icons = {
        "ic_add_square_fill": "add-square-fill",
        "ic_allergen_shield_fill": "allergen-shield-fill",
        "ic_checkbox": "checkbox",
        "ic_checkbox_checked_fill": "checkbox-checked-fill",
        "ic_clock_check_fill": "clock-check-fill",
        "ic_arrow_back": "arrow-back-fill",
        "ic_ban": "ban",
        "ic_ban_fill": "ban-fill",
        "ic_check_circle_fill": "check-circle-fill",
        "ic_chevron_down": "chevron-down-fill",
        "ic_chevron_left": "chevron-left-fill",
        "ic_chevron_right": "chevron-right-fill",
        "ic_close": "close-fill",
        "ic_cloud": "cloud-fill",
        "ic_document": "document-fill",
        "ic_edit": "edit-fill",
        "ic_heart": "heart",
        "ic_heart_fill": "heart-fill",
        "ic_image_fill": "image-fill",
        "ic_peanut": "peanut-fill",
        "ic_plus": "plus-fill",
        "ic_refresh": "refresh-fill",
        "ic_search": "search-fill",
        "ic_settings": "settings-fill",
        "ic_sparkles": "sparkles-fill",
        "ic_tab_diary": "calendar-fill",
        "ic_tab_home": "home-fill",
        "ic_tab_products": "carrot-fill",
        "ic_tab_profile": "user-fill",
        "ic_trash": "trash-fill",
        "ic_menu": "menu",
        "ic_warning_fill": "warning-fill",
    }
    icon_sources = {name: android / "icons" / f"{svg}.svg" for name, svg in ui_icons.items()}
    missing_icons = [str(src) for src in icon_sources.values() if not src.is_file()]
    if missing_icons:
        sys.exit("Нет SVG для иконок: " + ", ".join(missing_icons))

    if icons_only:
        import_icons(APP / "Assets.xcassets/Icons", icon_sources)
        return

    APP.mkdir(parents=True, exist_ok=True)
    shutil.copy(main_src / "assets/catalog.json", APP / "catalog.json")

    fonts = APP / "Fonts"
    fonts.mkdir(exist_ok=True)
    shutil.copy(main_src / "res/font/onest.ttf", fonts / "Onest.ttf")

    xcassets = APP / "Assets.xcassets"
    write_json(xcassets / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    count = import_product_vectors(android, xcassets)

    if icon:
        appicon = xcassets / "AppIcon.appiconset"
        appicon.mkdir(parents=True, exist_ok=True)
        subprocess.run(["sips", "-s", "format", "png", "-z", "1024", "1024", str(icon), "--out", str(appicon / "icon.png")],
                       check=True, capture_output=True)
        write_json(appicon / "Contents.json", {
            "images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1},
        })

    icons_dir = xcassets / "Icons"
    # В Icons также хранятся собственные SVG чата, которых нет в android/icons.
    write_json(icons_dir / "Contents.json", {"info": {"author": "xcode", "version": 1}})

    import_icons(icons_dir, icon_sources)

    ru = read_strings(main_src / "res/values/strings.xml")
    en_xml = main_src / "res/values-en/strings.xml"
    en = read_strings(en_xml) if en_xml.exists() else {}
    fallback = json.loads((ROOT / "tools/strings.en.json").read_text(encoding="utf-8"))
    missing = []
    for key in ru:
        if key not in en:
            base = key.split("#")[0]
            if key in fallback:
                en[key] = fallback[key]
            elif key.endswith(("#few", "#many")):
                continue  # в английском только one/other
            else:
                missing.append(key)
    for key, value in fallback.items():  # английские plurals (#other), которых нет в русском наборе ключей
        if key.split("#")[0] in {k.split("#")[0] for k in ru} and key not in en:
            en[key] = value
    if missing:
        sys.exit(f"Нет английского перевода: {', '.join(missing)} — добавьте в tools/strings.en.json")
    write_xcstrings(APP / "Localizable.xcstrings", ru, en)
    print(f"catalog.json, {count} product images, strings, font{', icon' if icon else ''} → {APP}")


def flattened_icon(src: Path, size: int) -> str:
    """Убираем SVG mask до компиляции: Xcode растеризует её отдельно от векторного силуэта."""
    svg = src.read_text(encoding="utf-8")
    if "<mask" not in svg:
        if size == 24:
            return svg
        return svg.replace('width="24" height="24"', f'width="{size}" height="{size}"', 1)

    try:
        import pathops as sk
        from fontTools.svgLib.path import parse_path
        from fontTools.pens.svgPathPen import SVGPathPen
    except ImportError:
        sys.exit("Для импорта иконок запустите uv run tools/import_android_assets.py")

    root = ET.fromstring(svg)
    mask = root.find("{*}mask")
    group = root.find("{*}g")
    background = mask.find("{*}rect") if mask is not None else None
    # Формат Android icons/: чёрные пути на белой маске вырезаются только из группы.
    if (root.get("viewBox") != "0 0 24 24" or len(root.findall("{*}mask")) != 1
            or len(root.findall("{*}g")) != 1 or group.get("mask") != f"url(#{mask.get('id')})"
            or background is None or background.attrib != {
                "width": "24", "height": "24", "fill": "#ffffff", "stroke": "none"
            }
            or len(root.findall(".//{*}rect")) != 1
            or any(el.get("stroke") != "#000000" or el.get("fill") not in ("none", "#000000")
                   for el in mask.findall("{*}path"))
            or any("transform" in el.attrib for el in root.iter())
            or any(el.tag.split("}")[-1] not in ("mask", "svg", "g", "path", "rect") for el in root.iter())):
        raise ValueError(f"Неподдерживаемая маска иконки: {src}")

    def outline(parent):
        result = sk.Path()
        for el in parent.findall("{*}path"):
            attrs = {**root.attrib, **parent.attrib, **el.attrib}
            path = sk.Path()
            parse_path(el.attrib["d"], path.getPen())
            if attrs.get("fill") != "none":
                result = sk.op(result, path, sk.PathOp.UNION)
            if attrs.get("stroke", "none") != "none":
                path.stroke(float(attrs["stroke-width"]), sk.LineCap.ROUND_CAP, sk.LineJoin.ROUND_JOIN, 4)
                path.convertConicsToQuads(0.001)
                result = sk.op(result, path, sk.PathOp.UNION)
        return result

    cut = sk.op(outline(group), outline(mask), sk.PathOp.DIFFERENCE)
    # Дополнительные детали вне группы (например, ботва моркови) не маскируются.
    shape = sk.op(cut, outline(root), sk.PathOp.UNION)
    pen = SVGPathPen(None, ntos=lambda n: str(round(n, 4)))
    shape.draw(pen)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 24 24">\n'
        f'  <path fill="#000" fill-rule="evenodd" d="{pen.getCommands()}"/>\n'
        '</svg>\n'
    )


def import_icons(icons_dir, icon_sources):
    # Не увеличиваем 24 pt до размеров кнопки и плиток во время отрисовки.
    tiles = {name + "_32": icon_sources[name] for name in ("ic_ban", "ic_check_circle_fill", "ic_warning_fill")}
    for ic_name, src in {**icon_sources, **tiles}.items():
        size = 32 if ic_name in tiles else 30 if ic_name == "ic_add_square_fill" else 24
        svg = flattened_icon(src, size)
        imageset = icons_dir / f"{ic_name}.imageset"
        imageset.mkdir(parents=True, exist_ok=True)
        (imageset / f"{ic_name}.svg").write_text(svg, encoding="utf-8")
        write_json(imageset / "Contents.json", {
            "images": [{"filename": f"{ic_name}.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"template-rendering-intent": "template", "preserves-vector-representation": True},
        })


def import_product_vectors(android: Path, xcassets: Path) -> int:
    sources = {"product_" + svg.stem.replace("-", "_"): svg
               for svg in (android / "design/icon-color/products").glob("*.svg")}
    names = {p.stem for p in (android / "app/src/main/res/drawable-nodpi").glob("product_*.webp")}
    if not names or names - sources.keys():
        sys.exit(f"Проверьте исходники SVG продуктов: {sorted(names - sources.keys())}")
    products = xcassets / "Products"
    info = {"author": "xcode", "version": 1}
    write_json(products / "Contents.json", {"info": info})
    for name in sorted(names):
        imageset = products / f"{name}.imageset"
        imageset.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(sources[name], imageset / f"{name}.svg")
        write_json(imageset / "Contents.json", {
            "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
            "info": info,
            "properties": {"template-rendering-intent": "original", "preserves-vector-representation": True},
        })
        (imageset / f"{name}.png").unlink(missing_ok=True)
    return len(names)


def import_recipes(main_src: Path):
    shutil.copy(main_src / "assets/recipes.json", APP / "recipes.json")
    images = APP / "Assets.xcassets/Recipes"
    write_json(images / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    for photo in sorted((main_src / "res/drawable-nodpi").glob("recipe_*.jpg")):
        imageset = images / f"{photo.stem}.imageset"
        write_json(imageset / "Contents.json", {
            "images": [{"filename": photo.name, "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
        })
        shutil.copy(photo, imageset / photo.name)


def write_json(path: Path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def android_text(el) -> str:
    text = "".join(el.itertext())
    text = text.replace("\\'", "'").replace('\\"', '"').replace("\\n", "\n")
    # Android хранит неразрывный пробел как `\u00A0`; в String Catalog нужен сам символ (иначе он виден текстом).
    text = re.sub(r"\\u([0-9a-fA-F]{4})", lambda m: chr(int(m.group(1), 16)), text)
    if len(text) >= 2 and text[0] == '"' and text[-1] == '"':
        text = text[1:-1]
    # %1$s → %1$@ (строки в Swift — объекты); %d/%1$d и %% остаются.
    return re.sub(r"%(\d+\$)?s", lambda m: "%" + (m.group(1) or "") + "@", text)


def read_strings(xml_path: Path) -> dict:
    """Android strings.xml → {ключ: текст}; plurals → `<name>#<quantity>`."""
    out = {}
    for el in ET.parse(xml_path).getroot():
        name = el.get("name")
        if el.tag == "string":
            out[name] = android_text(el)
        elif el.tag == "plurals":
            for item in el.findall("item"):
                out[f"{name}#{item.get('quantity')}"] = android_text(item)
    return out


def write_xcstrings(path: Path, ru: dict, en: dict, merge: bool = False):
    """String Catalog: исходный язык ru, перевод en. Xcode компилирует его в ru.lproj / en.lproj."""
    unit = lambda v: {"stringUnit": {"state": "translated", "value": v}}
    strings = json.loads(path.read_text(encoding="utf-8"))["strings"] if merge else {}
    for key in sorted(set(ru) | set(en)):
        loc = {}
        if key in ru:
            loc["ru"] = unit(ru[key])
        if key in en:
            loc["en"] = unit(en[key])
        strings[key] = {"extractionState": "manual", "localizations": loc}
    data = {"sourceLanguage": "ru", "strings": strings, "version": "1.0"}
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
