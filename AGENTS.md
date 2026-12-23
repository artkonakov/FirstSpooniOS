# AGENTS.md — FirstSpoon iOS

Инструкция для AI-агентов. Читать перед любой правкой.

## Как мы делаем продукт (читать первым)

Мы делаем не программу, а продукт, который заботится о родителе и малыше. Любая правка — экран, текст, правило, рекомендация —
проверяется глазами пользователя:

- **Встань на место родителя.** Уставший человек, ребёнок на руках, телефон в одной руке, тревога «а вдруг аллергия».
  Что он видит на экране прямо сейчас? Что ему непонятно? Что он сделает дальше? Задавай эти вопросы до кода.
- **Ценность видна.** Пользователь должен чувствовать, что приложение ему помогает: подсказывает следующий шаг, объясняет
  «почему», бережёт от ошибки, показывает прогресс. Если экран только хранит данные — он не доделан.
- **Один понятный следующий шаг.** На экране не должно быть противоречивых или повторяющихся предложений
  (один продукт — одна карточка; нельзя одновременно «дайте ещё раз» и «на сегодня всё»).
- **Логика продукта — не догадки.** Правила введения прикорма, рекомендаций, пауз записаны в
  [docs/product-rules.md](docs/product-rules.md). Меняешь поведение — сначала правишь документ (и черновик в `design/`),
  согласуешь с пользователем, потом код и тесты. Код и документ не должны расходиться.
- **Тексты — человеческие.** Без внутренних слов («серия», «введение», «категория» как тег). Сначала факт и что делать,
  потом правило. Медицинское — бережно, без запугивания, с советом обратиться к врачу, где это нужно.
  Правила редактуры (пунктуация, тон, форма) — [~/Documents/Claude/FirstSpoon Android/docs/copy-rules.md](~/Documents/Claude/FirstSpoon Android/docs/copy-rules.md); в частности, без точки в конце
  последнего предложения.
- **Думай о системе целиком.** Меняя логику под один случай, сразу проверь, как это влияет на остальные правила,
  экраны и данные (оба приложения, офлайн, несколько детей, свои продукты, реакции, смена дня). Выпиши пограничные
  случаи и пройди каждый мысленно до кода; в `docs/product-rules.md` — раздел «Пограничные случаи».
- **Не ломаем молча.** Если изменение нельзя сделать, не сломав другое, — сразу скажи об этом пользователю и предложи
  альтернативы.
- **Есть несколько путей — дай выбор.** Опиши варианты, чем они отличаются для родителя и для кода, и какой
  рекомендуешь; решает пользователь.
- **Черновики — в `design/`.** Состояния экрана и формулировки сначала в HTML-черновике (см. `design/README.md`),
  потом в Android и iOS одинаково.

**Продуктовые правила — общий источник правды для обоих приложений:**
`~/Documents/Claude/FirstSpoon Android/docs/product-rules.md` (введение прикорма, серии, паузы, рекомендации).
Меняешь поведение — сначала документ, согласовать с пользователем, потом код в Android и iOS. Правила с пометкой 📝 —
черновики, ещё не утверждены: не реализовывать. HTML-черновики экранов — в `design/` Android-репозитория
(`~/Documents/Claude/FirstSpoon Android/design/README.md`).
Медицинские источники и выводы для прикорма — [база знаний](docs/complementary-feeding/knowledge-base.md), сравнение и черновики стратегий — [подбор следующего продукта](docs/complementary-feeding/recommendation-draft.md).


## Что это

Нативная iOS-версия дневника прикорма «Ложку за маму»: Swift, SwiftUI, GRDB (SQLite), async/await, URLSession.
Аналог Android-версии `~/Documents/Claude/FirstSpoon Android` — её `AGENTS.md` и `ARCHITECTURE.md` остаются источником
правды по функциональности, инвариантам и API. Бизнес-правила перенесены **один в один**; меняется правило — менять обе платформы.
Сервер — `~/Documents/auth-function` (API в `API.md`), только боевой `https://api.littlebite.app/`.
Старый RN-клиент `~/Documents/First-spoon` — только источник данных, код оттуда не копируется.

- Bundle ID: release `app.littlebite`, debug `app.littlebite.dev` (как applicationId в Android; для App Store ещё не согласовано).
- iOS 17+, Xcode 27, Swift 6 toolchain (язык Swift 5 в приложении), GRDB 7 через SPM.
- `FirstSpoon.xcodeproj` написан руками без генераторов: папка `FirstSpoon/` — synchronized folder
  (новые файлы попадают в таргет сами, pbxproj править не нужно).

## Состояние (2026-12-17)

| Функция | Статус | Где |
|---|---|---|
| Проверка 23.12.2026 · каталог v3 (102 продукта), три разных дня, пауза на 7 дней после двух отказов, черновик по ребёнку, снятие отметок при удалении, перенос длинных заметок PDF | iOS · см. ParentReviewRulesTests, audit/after | Общие правила в Android docs/product-rules.md |
| Доменные правила: FeedingRules, ChildProfile, рекомендации (Gate/Filter/Scorer), ReminderRules, Subscription/Entitlement | ✅ 130 XCTest; сценарии и golden-симуляции — **те же файлы, что в Android**, совпадают байт в байт | `Core/Sources/FirstSpoonCore` |
| Приветствие: «Продолжить» (гость), «У меня уже есть аккаунт», документы в SFSafariViewController | ✅ проверено в симуляторе | `UI/Auth/WelcomeView.swift` |
| Гость: флаг сразу, `POST /auth/anonymous` в фоне (повтор при старте) | ✅ код; в симуляторе — только с `debug_offline` (без сервера) | `AuthRepository.startAnonymous/ensureAnonymous` |
| Вход email + OTP на боевом сервере | ✅ проверено в симуляторе 2026-11-15 (e2e-ios): `/auth/email` и `/auth/email/verify` → 200, сессия, онбординг, почта в настройках | `UI/Auth/AuthViews.swift`, `AuthRepository` |
| Повтор кода (60 с), привязка почты в настройках, «Войти в этот аккаунт» | ✅ код, вживую не проверено | `AuthViewModel`, `LinkEmailFlow` |
| Refresh на 401 (один на всех), 410 ACCOUNT_DELETED → выход и очистка | ✅ код, тестов нет | `Core/Network/ApiClient.swift` |
| Анкета из 10 шагов, цели, знакомство с прикормом, данные ребёнка, продукты и вопросы профиля. Черновик в Keychain без фотографии. После сохранения 5 секунд подготовки. Вкладки строятся под экраном подготовки, затем сразу видна Главная без шторки Плюса | Проверено в симуляторе для пустого списка и одного знакомого продукта, включая восстановление шага | `UI/Onboarding`, `TokenStore` |
| Системный таб-бар (`TabView`) Главная / Дневник / Продукты / Рецепты / Профиль, у каждой вкладки свой `NavigationStack` | ✅ проверено | `UI/Navigation/MainFlow.swift` |
| Кастомные иконки интерфейса (залитые SVG из Android `icons/` → `Assets.xcassets/Icons`, шаблонные): таб-бар, кнопки «+», строки (настройки/документ/дата), сердечко, бейджи статусов, стрелка назад; в каталоге стрелка справа | ✅ проверено на симуляторе 2026-11-22 | `Assets.xcassets/Icons`, `tools/import_android_assets.py`, `UI/Components/*` |
| Навигация с системным возвратом и своим ic_chevron_left, включая ручные переходы внутри теста готовности | На iPhone 17 и SE проверены карточка продукта, запись, статьи, вход, анкета и свайп назад | `SystemBars` |
| Векторные иконки продуктов из Android design/icon-color/products, иконки чата в размере отображения | 102 SVG продуктов, для всех включено сохранение вектора | `tools/import_android_assets.py`, `Assets.xcassets` |
| Главная с меню выбора ребёнка слева, рекомендацией и прогрессом. Проверка готовности отдельно на главной и в профиле | Проверен переход от проверки к первой рекомендации | `UI/Home`, `ReadinessCheck` |
| Адаптивный интерфейс iOS, Onest с Dynamic Type, переносы легенды, группы продуктов, отметки списком на узком экране | Проверены iPhone 17 и SE, крупный шрифт и тёмная тема статистики | [Сверка с Android](docs/android-ios-parity-plan.md) |
| Цельная полоса прогресса и облачко вопроса в анкете и проверке готовности, выбор ответов, плитки и состав блюда. Обводка 2 pt, при мультивыборе также чекбокс | На iPhone SE проверены несколько целей, смена одного ответа и выбор плитки | `UI/Components/Inputs.swift` |
| Статьи на главной с обложками одного размера и переносом заголовков, список и чтение | В симуляторе проверены карточки, переходы по разделам и источники | `UI/Home/Guides.swift` |
| Подсветка входа в чат один раз за запуск с учётом Reduce Motion и запасом под ореол, без градиентной подложки над табами | На iPhone 17 проверены запуск и возврат с другой вкладки | `UI/Assistant/AssistantEntry.swift` |
| Статистика прикорма: тап по карточке «N из 100» на главной → экран «Как идёт прикорм» с календарём проб по месяцам (чипы-переключатель месяцев от первой пробы до текущего, даты и картинки продуктов, реакция, паузы, «+N» при нескольких пробах) и прогрессом по группам продуктов с переходом в каталог, пустое состояние; бесплатно | ✅ 8 XCTest `FeedingStatsTests` и тест дня недели в `DomainTests`. На iPhone 17 проверены смена месяца, сводка и переход к первой пробе из пустого состояния | `Core/.../FeedingStats.swift`, `UI/Stats/*`, `UI/Components/Progress.swift` |
| Дневник по дням, тап — редактирование. Из пустого дневника сначала открывается выбор продукта | На SE проверены отмена выбора, создание и удаление пробы | `UI/Diary/*` |
| Рецепты: 12 блюд офлайн, подбор для активного малыша, запись блюда с составом, реакцией, заметкой и фото. Записи блюд хранятся на устройстве и отображаются в дневнике, на главной за сегодня и в PDF. Количество блюда указывают в заметке | ✅ сценарий записи блюда и проверки формы на симуляторе, внутренний TestFlight 1.1.1 (16) | `UI/Recipes/*`, `Core/Sources/FirstSpoonCore/Recipes.swift` |
| Продукты: системный поиск (`.searchable`), фильтры, категории, ♥; свой продукт («+» в навбаре) | ✅ список и поиск-поле проверены; свой продукт — нет | `UI/Catalog/*` |
| Страница продукта: описание, первая порция, статус, отметки, пробы, ♥ в навбаре, предупреждение об аллергене, удаление своего | ✅ проверено открытие | `UI/Product/*` |
| Чат на русском открывается через fullScreenCover над вкладками. Вход по подтверждённой почте, отдельное согласие, боковая история по аккаунту и ребёнку, подсказки, источники, жалоба в Release и локальная рекомендация | iPhone 17 офлайн с тестовой историей, без отправки вопросов и жалоб на сервер. Для локального просмотра без почты только в Debug на чистой установке используйте `-debug_offline YES -demo_data YES -demo_chat YES` | `UI/Assistant`, `AssistantPilot`, `AssistantQuotaState` |
| Проба: новая/редактирование, дата-время, приём пищи, количество, реакция, симптомы, заметка, удаление | ✅ сохранение проверено | `UI/Entry/*` |
| Дети: добавить/редактировать (имя, дата, пол, вопросы профиля)/удалить/переключить | ✅ код, вживую не проверено | `UI/Profile/*` |
| Настройки: напоминания, привязка почты / выход, удаление данных/аккаунта; debug: «Пройти онбординг заново» | ✅ код | `UI/Settings/*` |
| Локальные уведомления о пробах, полугодии и незавершённой анкете. Для анкеты только с ранее выданным разрешением. Устаревший переход возвращает на главную | Маршруты проверены тестами, реальная доставка через сутки не проверена | `ReminderScheduler`, `ReminderDestination`, `MainFlow` |
| AppMetrica с общим для Android ключом. В Debug проверять через LogTracker | Проверены каталог событий и логи первой сессии. Фоновая доставка учитывается только для наблюдаемых уведомлений | `AnalyticsCatalogTests`, [события](docs/analytics.md) |
| Экспорт дневника в PDF с Плюсом на русском языке: Профиль → «Экспорт дневника в PDF» (активный ребёнок), A4 на устройстве, лист «Поделиться» / «Сохранить в Файлы»; «Дневник прикорма — <Имя> — yyyy-MM-dd.pdf» | ✅ проверено в симуляторе 2026-11-15 (1 страница; многостраничная разбивка проверена в audit/after/data) | `Data/Export/DiaryPdfExporter.swift`, `ProfileView` |
| Фото ребёнка: PhotosPicker без разрешений, квадрат 512 px JPEG, только локально; выбор фото в редакторе ребёнка после онбординга; аватар на главной, в меню выбора ребёнка, в Профиле | ✅ проверено в симуляторе (редактор, сохранение, показ) | `Data/Local/PhotoStore.swift`, `UI/Components/PhotoPicker.swift` |
| Фото своего продукта: создание и **новое** редактирование своего продукта (карандаш на его странице); вместо буквы в карточках, на странице, в выборе продукта | ✅ проверено (создание с фото, удаление фото → файл стёрт) | `CustomProductView(editId:)`, `ProductThumb` |
| Фото в пробах: до 5 на пробу, **только из галереи** (PhotosPicker, без разрешения; камеры нет — решение пользователя 2026-11-18): без фото — «Добавить фото», с фото — плитка «+» в конце ряда; миниатюры с ✕, просмотр на весь экран; подсказка «добавьте фото сыпи» при «Сомнительно»/«Плохо»; кнопка со счётчиком фото в дневнике и на странице продукта; PDF: «Фото в отчёте» — без фото / при реакции / все (выбор запоминается) | ✅ проверено в симуляторе 2026-11-18: галерея, сохранение, редактирование, удаление фото и пробы (файлы стёрты), PDF во всех трёх режимах; плитка «+», лимит 5, «Добавить фото» — 2026-11-18. Импорт и сохранение фото повторно проверены на iPhone 17 | `UI/Entry/EntryPhotos.swift`, `DiaryPdfExporter`, `ProfileView` |
| Блокирующий экран «Нет доступа к интернету» при запрете сети для приложения (не авиарежим, не сбой сети), «Открыть настройки», снимается сам | ✅ экран проверен через debug-флаг; реальный запрет в симуляторе не воспроизвести | `Core/Network/NetworkAccessMonitor.swift` |
| Локализация ru / en по языку телефона (ru + СНГ → русский, иначе английский): интерфейс, каталог, даты, время, plurals, PDF; название «Ложку за маму» / «LittleBite»; Настройки → «Язык» открывает страницу приложения в «Настройках» iOS (`UIApplication.openSettingsURLString`) — пункт «Язык» там есть, только если в телефоне больше одного языка; Настройки → уведомления открывают страницу уведомлений приложения (`UIApplication.openNotificationSettingsURLString`). Своих экранов настроек в приложении нет — системные страницы приложения, не корень системы | ✅ тесты `AppLocaleTests`; проверено в симуляторе на en (iPhone, iPad) | `AppLocale` (Core), `UI/Common/Strings.swift`, `Resources/*.xcstrings` |
| Скриншоты App Store ru и en (iPhone 6.9", iPad 13") — без касаний: `-demo_data YES -debug_offline YES`, затем `-demo_screen home_progress\|diary\|catalog\|product:broccoli\|entry` (только debug) | ✅ | `store/screenshots`, `store/screenshots-en`, `App/DemoData.swift` |
| Плюс доступен только при первом языке ru, регион и язык перевода не влияют. Шторка с входом и отключённой кнопкой сайта, без StoreKit и автоматического показа после анкеты | В симуляторе проверены ru, en, kk и переход к вводу почты. PDF и закрытые статьи требуют Плюса, экстренные статьи открыты всем | `PaidAccess`, `PlusStore`, `GuidesView` |
| Синхронизация дневника | Debug и внутренний TestFlight с `ASSISTANT_PILOT`; в App Store дневник локальный | `Data/Sync/DiarySync.swift`, `UI/Settings/DiarySyncView.swift` |
| Демо-данные и переходы по уведомлениям | Реализованы. Витрины компонентов нет | `DemoData`, `ReminderInbox` |

## Структура

```
Core/                         Swift-пакет FirstSpoonCore: чистый Swift (только Foundation), без UIKit/SwiftUI/GRDB
  Sources/FirstSpoonCore/     LocalDate/LocalTime/LocalDateTime (без часовых поясов, как java.time), Models, FeedingRules,
                              ChildProfile, ReminderRules, Recommendation/*, Billing/Subscription, CatalogPayload
  Tests/FirstSpoonCoreTests/  порт Android unit-тестов; Resources/ = копия Android src/test/resources/recommendation
FirstSpoon/
  App/                        FirstSpoonApp (точка входа, RootView), AppContainer (ручной DI, rootGraph)
  Core/Analytics/             AppMetricaTracker, LogTracker (debug) — каталог событий в Core/Analytics.swift
  Core/Network/               ApiClient (ApiResult/ApiError, refresh, 410, debug_offline), Dto
  Core/Session/               TokenStore (Keychain), SessionManager
  Core/Notifications/         ReminderScheduler
  Data/Local/                 AppDatabase (GRDB, миграции), Records, PhotoStore (фото на устройстве)
  Data/Export/                DiaryPdfExporter (PDF дневника)
  Data/Repository/            Auth, Catalog, Diary, Recommendation, Stores (онбординг, активный ребёнок, напоминания)
  UI/Theme                    цвета, стили Onest из Android Theme.kt через .appText(.bodyLarge) и другие роли, внешний вид системных панелей (SystemBars)
  UI/Components               общие компоненты (аналоги ui/components/* в Android)
  UI/Common                   L (строки), UiLocale (даты, plurals), Labels (подписи перечислений и вопросов)
  UI/<feature>/               экраны; UI/Navigation/MainFlow — вкладки и маршруты
  Resources/                  catalog.json, Assets.xcassets (иконка, Products/product_*), Fonts/Onest.ttf,
                              Localizable.xcstrings (ru+en, генерируется), IOS.xcstrings (ru+en, руками),
                              InfoPlist.xcstrings (название: «Ложку за маму» / «LittleBite»)
tools/import_android_assets.py   импорт каталога, картинок, строк, шрифта, иконки и иконок интерфейса из Android
docs/screenshots/             скриншоты из симулятора
```

## Ключевые правила и инварианты

Всё из раздела «Ключевые правила» Android `AGENTS.md` действует и здесь. Отличия и iOS-специфика:

**Доменная логика**
- Только в `Core`. Новое правило → Core + XCTest → то же правило и тест в Android (и наоборот).
- Даты — `LocalDate`/`LocalDateTime` из Core (дни/минуты от эпохи), не `Date`/`Calendar`: арифметика совпадает с Android.
- `scenarios.json` и `simulation_*.golden.txt` — копии из Android. Изменились там → скопировать сюда.
  Принять новое поведение: `UPDATE_GOLDEN=1 swift test` (и в Android тоже).
- Порядок обхода словарей в Swift случайный: где Android опирается на порядок `LinkedHashMap` (серии, «Вводим сейчас»),
  порядок восстановлен явно — по первому появлению продукта в пробах (дата ↓). Не заменять на `Dictionary.values`.
- Рекомендации — правила в Android `docs/product-rules.md` («Серия: одна за раз», «Одна проба вводимого продукта в день»,
  «Алгоритмы рекомендаций»). Алгоритмы — данные: `Core/Sources/FirstSpoonCore/Resources/recommendation/` (копия Android
  `shared/recommendation/`), `Strategies.config()` собирает конфиг (приложение — `classic`). Одна серия за раз — `Series`
  (общая для движка и напоминаний). Новый ресурс в `Package.swift` Xcode подхватывает только после clean build.

**Состояние и навигация**
- Корневой граф — только `AppContainer.rootGraph` (auth → onboarding → preparation → main). Экраны после входа/выхода/онбординга никуда не переходят.
- Репозитории — `@MainActor @Observable`, читают GRDB синхронно и перечитывают состояние после каждой записи (`reload()`).
  Экраны берут данные из репозиториев через `@Environment(AppContainer.self)`.
- **Навигация нативная** (решение пользователя): системный `TabView` и системный навбар. Заголовок — `.navigationTitle`
  (большой на корне вкладки, `.inline` на странице продукта и в онбординге), «назад» — системная, действия — `.toolbar`,
  поиск — `.searchable`, выбор ребёнка — `Menu` в навбаре. Самодельные верхние панели и таб-бар не возвращать.
  Шрифт Onest в заголовках навбара задаётся через `SystemBars.configure()` (UINavigationBarAppearance), фон — системный.
- После анкеты `MainTransition` заранее создаёт вкладки под экраном подготовки. Пока `mainVisible == false`, не запускайте запрос разрешений, переход по уведомлению, подсветку чата и аналитику показа карточек. После 5 секунд убираем подготовку без дополнительной анимации. Проверяйте время по кадрам записи и по логам.
- Навигация — стандартная iOS (решение пользователя 2026-11-19, «вариант 1»): системный `TabView`, у каждой вкладки свой
  `NavigationStack` (`TabStack` в `MainFlow`) со своим `Navigator` в environment и всеми маршрутами `Route` (`.routes()`).
  Заголовок, кнопки навбара и `.searchable` задаёт **сам экран** (Главная — имя ребёнка и `ChildMenu`, «Продукты» — поиск и «+»).
  Таб-бар виден и на вложенных экранах (продукт, проба…), стек вкладки сохраняется при переключении. Не прятать таб-бар и
  не ставить общий `NavigationStack` поверх `TabView` — вложенные стеки SwiftUI тогда игнорирует, заголовки моргают.
  Нижняя кнопка экрана (`.bottomAction`) стоит над таб-баром, подложка уходит до низа экрана.
- Главная кнопка экрана внизу («Новая запись», «Сохранить») — `.bottomAction { AppButton(...) }`, не в VStack под ScrollView.
- **SwiftUI-ловушка:** не создавать модель в `.onAppear` у `Group { if let model {…} }` — у пустого контейнера `onAppear`
  не вызывается, получается белый экран (был такой баг). Создавать в `@State` дочернего view или в непустом контейнере.

**Хранение**
- БД `first_spoon.sqlite` (Application Support, исключена из бэкапа). Схема пользовательских таблиц совпадает с Room v4
  (UUID, `created_at/updated_at/deleted_at`, мягкое удаление, `entries.product_id` без FK). Изменение схемы — новая миграция в
  `AppDatabase.migrator`, старые не трогать.
- Фото ребёнка и своего продукта — **только на устройстве**: `Application Support/photos/<uuid>.jpg` (не в бэкапе),
  в БД — имя файла (`children.photo`, `custom_products.photo`, миграция `v2_photos`); не синхронизируются.
  Файл стирается при замене/удалении фото, удалении ребёнка или продукта, выходе и удалении данных (`PhotoStore.deleteAll`).
  На экранах редактирования — `PhotoDraft`: выбранные, но не сохранённые снимки стираются при уходе с экрана.
  `saveChild(photo:)`: `.none` — не трогать фото (иначе повторный онбординг стёр бы его).
- Фото проб (`entries.photos`, JSON-список имён по порядку, миграция `v3_entry_photos`) — в той же папке, **без обрезки**:
  длинная сторона 1280 px, JPEG 0.85 (`PhotoStore.saveEntryPhoto`). Черновик — `EntryPhotosDraft`: файл пишется при выборе, в пробу
  попадает только по «Сохранить»; ушли без сохранения — стирается. Убранные из пробы фото стирает `updateEntry`, фото удалённой
  пробы — `deleteEntry` (мягкое удаление записи, но файлы сразу), фото проб удалённого ребёнка — `deleteChild`.
  Без фото — кнопка «Добавить фото»; с фото — плитка «+» в конце ряда (сразу открывает выбор, мультивыбор не больше
  оставшихся мест, спиннер во время обработки, на 5 фото пропадает. Сохранение пробы доступно после импорта всех выбранных снимков). При запуске `PhotoStore.retainOnly(db.referencedPhotos())` стирает файлы без ссылки в БД
  (черновики, если приложение закрыли посреди редактирования).
  Просмотр — только `.sheet`, не `.fullScreenCover`: полноэкранное окно вызывает `onDisappear` экрана пробы и стёрло бы черновик.
- PDF с фото: миниатюры ~4 см высотой, пропорции сохраняются, переносятся по строкам и страницам, пережаты до ~1000 px JPEG.
  Режим (`DiaryPdfExporter.PhotoMode`: `none`/`reactions`/`all`) спрашиваем, только если у ребёнка есть фото проб; последний
  выбор — `@AppStorage("export_photos")`, по умолчанию «При реакции». Фото покидают устройство только в PDF, который пользователь
  отправляет сам, — анкету App Privacy не меняем.
- Каталог в БД **не** хранится (отличие от Android): read-only, читается из `catalog.json` (`CatalogSource`). Свои продукты — в `custom_products`.
- Токены и почта — Keychain, `AfterFirstUnlockThisDeviceOnly`. Keychain переживает удаление приложения → на первом запуске
  новой установки (`installed` в UserDefaults) сессия стирается.
- Настройки устройства (онбординг, активный ребёнок, гость, владелец данных, напоминания) — UserDefaults, ключи как в Android prefs.

**Сеть**
- Блокирующий экран — только при запрете сети для приложения: `NWPath.status == .unsatisfied` и
  `unsatisfiedReason` = `.cellularDenied` / `.wifiDenied`. Авиарежим, нет сети, ошибки сервера — приложение работает офлайн,
  экран не показываем. Debug: `defaults write app.littlebite.dev debug_network_blocked -bool YES` (снять: `defaults delete`).

**PDF дневника** — `DiaryPdfExporter`: A4, Onest, всегда светлые цвета; вёрстка в два прохода (раскладка → «стр. N из M»).
Содержимое и имя файла — как в Android (общая спецификация 2026-11-15); меняется одно — менять обе платформы.

**Аналитика** — подробно в [docs/analytics.md](docs/analytics.md)
- [Как проверять конец анкеты](docs/analytics.md#как-проверять-конец-анкеты). Передавайте итоговые продукты один раз в `onboarding_completed` через `food_<id>=true`, без подставленных из дневника. События подготовки отправляйте один раз на показ, в завершении указывайте `destination`. Различайте фактический показ `paywall_opened` и пропуск `paywall_skipped`.
- Код шлёт события только через `Analytics.track(.x)`; SDK AppMetrica — только в `AppMetricaTracker`.
- Ключ, имена и параметры событий — **общие с Android**. Новое событие: case в `AnalyticsEvent` + `allNames` → вызов там,
  где действие точно произошло → строка в docs/analytics.md → то же в Android. `AnalyticsCatalogTests` сверяет всё это.
- Параметры сверяем с [каталогом](docs/analytics.md). Публичные ID каталога разрешены только для описанных там событий. ID и названия своих продуктов, медицинские ответы, тексты чата и URL запрещены. При изменении состава данных обновить «Конфиденциальность приложения» перед выпуском.

**Тексты и язык (ru / en)** — решение пользователя 2026-11-16, то же правило в Android
- Язык — по **первому** языку телефона, переключателя в приложении нет: ru и языки СНГ (be, uk, kk, ky, uz, tg, tk, hy, az, ka) →
  русский, всё остальное → английский. Правило — `AppLocale.resolve` в Core (тесты `AppLocaleTests`). Системный выбор iOS так не
  умеет, поэтому `L` читает строки из `<язык>.lproj` явно. Название на экране «Домой» (`InfoPlist.xcstrings`) выбирает система —
  там правило не действует (казахский телефон без русского в списке покажет «LittleBite»).
- После основного импорта выполнить `python3 -B tools/import_guides.py` для статей, иллюстраций, локализованных строк и иконок.
- Все тексты — по ключам из String Catalog, хардкода во View нет:
  - `Localizable.xcstrings` — генерирует `tools/import_android_assets.py` из Android `values/strings.xml` (ru) и
    `values-en/strings.xml` (en); ключи те же, что в Android, руками не править. Если английского ключа в Android нет —
    берётся из `tools/strings.en.json`, нет и там — скрипт падает со списком ключей;
  - `IOS.xcstrings` — только строки, которых нет в Android (сейчас `catalog_custom_category`, `custom_edit`), правится руками.
- `tools/import_android_assets.py` превращает `\u00A0` из Android-ресурсов в сам символ U+00A0 (иначе он виден текстом).
- В коде — `L.s("key", args…)`, plurals — `L.plural("key", n, args…)` (ключи `<name>#one|few|many` в ru, `#one|other` в en;
  категория — по выбранному языку), даты и время — `UiLocale` (`dayMonth`, `dayMonthYear`, `time`: «13:00» / «1:00 PM»),
  форматтеры с явной локалью, не системной. Каталог (названия, описания, первая порция, категории, аллергены) — из
  `catalog.json` на выбранном языке (`CatalogPayload.toCatalog`). PDF — тоже на выбранном языке (ключи `export_*` как в Android).

**Тексты: типограф и имя ребёнка** — правила в Android `docs/copy-rules.md` (общие для обоих приложений)
- Неразрывные пробелы (U+00A0) в `*.xcstrings` ставит `python3 tools/typograph.py` из репозитория Android (Android +
  iOS-каталоги; `--check` — только проверить; формат JSON и название приложения скрипт не трогает). `TypographyTests`
  (Core) падает, если в ru после короткого предлога/союза, перед « —» или между числом и словом обычный пробел
  (en — только число + слово).
- Имя ребёнка в падеже — `NameCases.inflect(name, sex:, case:)` (`Core/.../NameCases.swift`, порт Android `NameCases.kt`).
  Правила petrovich (MIT) — `Core/Sources/FirstSpoonCore/Resources/` (копия Android `shared/petrovich/`), кейсы —
  `Core/Tests/FirstSpoonCoreTests/Resources/name-cases.json` (копия `shared/tests/`) → `NameCasesTests`. Поменялись
  файлы в Android `shared/` — скопировать сюда. `nil` — склонять нельзя (несколько слов, пол не указан…) → в тексте
  «малыш» или фраза без падежа. Латиница — как есть. Всегда «малыш», не «малышка».

**UI**
- Внутри экранов — «крупно и мягко», как в Android: Onest (вариативный, вес через ось `wght` — `AppFont`), белые карточки 28
  на тёплом фоне, кнопки-пилюли 64. **Карточки всегда белые**, цвет статуса — только у бейджа/текста. Цвета — только `AppColors`.
- Экраны собираются из `UI/Components` (`AppCard`, `SectionTitle`, `AppButton`, `AppTextField`, `ChoiceTile`, `ChoiceRow`,
  `SegmentedControl`, `AppChip`, `ProductCard`, `StatusBadge`, `ActionRow`, `EmptyState`, `FlowLayout`…).

## Команды

```bash
cd Core && swift test                                   # тесты домена (на macOS, ~1 с)
cd Core && UPDATE_GOLDEN=1 swift test                   # принять новые траектории симуляции
xcodebuild -project FirstSpoon.xcodeproj -scheme FirstSpoon -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=27.2' -derivedDataPath build/DerivedData build
uv run tools/import_android_assets.py --icons-only  # обновить только иконки интерфейса, преобразовав маски SVG в контуры
uv run tools/import_android_assets.py --icon ~/Documents/First-spoon/assets/icon.png   # обновить каталог/картинки/строки из Android
xcrun simctl spawn booted defaults write app.littlebite.dev debug_offline -bool YES     # debug: сеть выключена, сервер не трогаем (снять: defaults delete …)
xcrun simctl spawn booted log stream --predicate 'category == "Analytics"'              # события аналитики в debug
xcrun simctl install booted build/DerivedData/Build/Products/Debug-iphonesimulator/FirstSpoon.app && xcrun simctl launch booted app.littlebite.dev
tools/upload_testflight.sh 2                              # сборка №2 → TestFlight (номер растёт с каждой загрузкой)
node tools/asc_api.mjs builds                           # статус обработки сборок
```

## Выкладка (App Store Connect)

- Приложение «Ложку за маму», Bundle ID `app.littlebite`, Apple ID приложения 6835090508, Team ID `93DY8Q8W67` (в проекте,
  подпись автоматическая). Debug — `app.littlebite.dev`, в App Store Connect не регистрируется.
- `tools/upload_testflight.sh [номер]` — Release-архив → подпись → загрузка в App Store Connect. Номер сборки
  (CFBundleVersion) растёт с каждой загрузкой. Подпись для App Store делает Apple Account, в который вошли в Xcode
  (Settings → Accounts): ключу с ролью App Manager облачная подпись недоступна.
- `node tools/asc_api.mjs apps|builds|whats-new|groups|add-to-group|versions|listing` — App Store Connect API (описание —
  в начале скрипта). Ключ — `~/.littlebite-keys/AuthKey_A2VCF6W9QB.p8` (роль App Manager; создаёт пользователь, вне git,
  не читать и не печатать). Key ID и Issuer ID — в скрипте, не секреты.
- `node tools/asc_api.mjs listing-set` / `screenshots` — тексты (`store/appstore.ru.json`) и скриншоты (`store/screenshots/{iphone,ipad}`,
  снимаются в debug с `-demo_data YES -debug_offline YES -demo_screen …`); `submit <сборка> --yes` — на проверку App Store.
  1.0 (2) отправлена на проверку 2026-11-16; на 2026-11-17 API показывает её как `REJECTED`.
- Английская страница (en-US): тексты `store/appstore.en.json` (из Android `store/listing.en.json`; имя «LittleBite», запасное —
  `nameFallback`; ссылки на `littlebite.app/en/…`), скриншоты `store/screenshots-en`:
  `node tools/asc_api.mjs listing-set store/appstore.en.json [--version X]` и
  `node tools/asc_api.mjs screenshots store/screenshots-en --locale en-US [--version X]`. Локализация создаётся сама.
  Новая версия — `version-create <номер>` (пока предыдущая не одобрена/отклонена-открыта, App Store Connect её не даст).
- Загрузка в TestFlight и выдача внутренним тестировщикам — по просьбе пользователя. Отправка версии на проверку
  в App Store и публикация — только с его подтверждения.
- Анкета App Privacy — по факту сборки: AppMetrica (взаимодействие с приложением, сбои, диагностика, идентификатор
  устройства), без рекламного ID и геолокации; почта — для входа.

## Осторожно

- API только боевой. Агент **не создаёт аккаунты**: «Продолжить» создаёт анонимный аккаунт на сервере, поэтому гостевой поток
  в симуляторе проверять только с `debug_offline`. Вход по почте — пользователь или e2e-аккаунт `e2e-ios@littlebite.app`
  (код в `~/Documents/First-spoon/.maestro/.env.local`, не печатать).
- Ключи, пароли, сертификаты — не читать и не выводить.
- Git: свой репозиторий, ветка `main`, веток под задачи не создаём. Коммитить и пушить — только по просьбе пользователя.
- Вход e2e в симуляторе: код не вводить руками и не печатать — положить в настройки приложения из `.env.local`
  (`defaults write app.littlebite.dev debug_otp -string "$(…)"`), экран кода (debug) подставит его один раз и сотрёт.
- Симулятор, загруженный (`simctl boot`) или приложение, запущенное из песочницы агента, наследует её сетевые ограничения →
  «Нет соединения». Загружать/запускать вне песочницы (или инструментом симулятора).
- `api.littlebite.app` (Yandex API Gateway) из сети этого Mac 2026-11-15 отвечал нестабильно (~1 из 5 TCP-соединений) —
  при «Нет соединения» сначала проверить `curl https://api.littlebite.app/warmup` вне песочницы.
- Инструмент симулятора не печатает кириллицу (нет вставки) — вводить латиницей; его скриншоты иногда отстают на одно действие.
- После изменения функциональности обновить таблицу «Состояние».
