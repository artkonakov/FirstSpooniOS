# Аналитика (AppMetrica)

Продуктовая аналитика iOS-приложения. Каталог событий — `Core/Sources/FirstSpoonCore/Analytics.swift`,
трекеры — `FirstSpoon/Core/Analytics/`. Тест `AnalyticsCatalogTests` (`cd Core && swift test`) проверяет, что этот файл
и каталог в коде совпадают. Тест также сверяет имена общих событий с Android (`core/analytics/AnalyticsEvent.kt`).

**Ключ AppMetrica общий с Android** (одно приложение в консоли). Сравнивайте воронки по ОС и версии приложения.
Платформа видна в разрезе «ОС». В Android RuStore Pay дополнительно отправляет `purchase_cancelled`,
`purchase_revenue` (In-App Revenue) и `restore_finished`. События покупки Android также включают канал сборки
в поле `store`. Интеграция StoreKit на iOS ещё не подключена.
На iOS после анкеты показываем подготовку 5 секунд, затем открываем Главную без шторки. Событие paywall_opened означает показ шторки Плюса, покупок в приложении нет. Подтверждение регистрации учитываем один раз на установку после сохранения анкеты. Готовность проверяется отдельно. Отправка уведомления на iOS фиксируется при наблюдаемом показе на переднем плане, фоновые показы могут не попасть в отчёт.

## Отличия от Android

В iOS нет экрана оплаты магазина и блока ServingGuideBlock. Поэтому нет событий MAIN_EVENT, trial_started, purchase_cancelled, purchase_revenue, restore_finished, paywall_load_failed, paywall_offer_selected и serving_guide_opened.
В общем каталоге зарезервированы purchase_started, purchase_completed, purchase_failed и restore_tapped. До подключения StoreKit они не отправляются. У открытия и закрытия Плюса есть source, поля store нет. Памятка feeding_handoff доступна только после записи. Синхронизация доступна во внутренней сборке.
Для premium_feature_used учитываем действующий доступ в момент отправки вопроса, подтверждения синхронизации, экспорта PDF или открытия закрытой статьи. Бесплатный вопрос не считается использованием Плюса.

## Как проверять конец анкеты

Разделяйте отчёт по ОС и сборке. Считайте уникальных пользователей в пределах одной анкеты. Повтор анкеты снова даёт итоговые события. Одинаковая секунда у нескольких событий сохранения ожидаема.

1. `onboarding_completed` подтверждает сохранение анкеты. `COMPLETED_REGISTRATION` добавляется только при первом сохранении на установке. Цели и другие разрешённые ответы могут дать несколько `onboarding_option_saved`.
2. В одной анкете с яблоком и брокколи без истории ожидайте одно `onboarding_completed` с `known_foods=2`, `food_apple=true` и `food_broccoli=true`. Если яблоко подставлено из дневника, число остаётся 2, а ключа яблока нет. Пустой выбор даёт 0 без ключей продуктов. Используйте только 19 кодов из FeedingReadiness. Для продуктов анкеты исключите отдельные `onboarding_option_changed`, `onboarding_option_saved` и `product_marked`. Ручная отметка в каталоге сохраняет своё событие.
3. `onboarding_preparation_started` фиксирует показ подготовки. Через 5 секунд `onboarding_preparation_completed` сообщает направление перехода. Повторное появление того же экрана не должно дублировать события. Отсутствие завершения само по себе не доказывает уход пользователя.
4. На Android при `destination=paywall` проверяйте следующее `paywall_opened` с `source=onboarding`. При `destination=home` проверяйте `paywall_skipped`. Если тарифы не готовы, причина — `offers_not_ready`. Если Плюс изначально активен или оплата недоступна, пропуск происходит сразу без событий подготовки.
5. На iOS ожидайте `destination=home`, затем `paywall_skipped` с причиной `unavailable` (нет оплаты), `active` (есть подписка) или `test` (тестовый доступ). Шторка автоматически не открывается. После перезапуска процесса ни одна платформа не повторяет подготовку.

Для проверки используйте логи Debug и тесты каталога. Сравнивая со старыми сборками, учитывайте, что в Android 0.7.1 (15) и предыдущей реализации iOS каждый выбранный продукт давал отдельный `onboarding_option_saved` с `step=known_foods`. В новых сборках долю выбравших брокколи считайте по наличию `food_broccoli=true` среди завершивших анкету.

## Как устроено

```
место в коде ──Analytics.track(.x)──▶ Analytics ──▶ AppMetricaTracker  (AppMetrica)
                                               └─▶ LogTracker        (только debug, os_log «Analytics»)
```

- **`AnalyticsEvent`** — каталог: `enum`, по case на событие, параметры типизированы (нельзя случайно отправить личные данные).
- **`Analytics`** — точка входа: `track(event)` раздаёт событие всем трекерам. Трекеры подключаются один раз в `AppDelegate`
  (`Analytics.install`). Без install события никуда не уходят (тесты, превью).
- **AppMetrica** (`AppMetricaTracker`, SPM `appmetrica-sdk-ios` 7.x, продукты `AppMetricaCore` + `AppMetricaCrashes`):
  сессии, падения + события ниже. Ключ — `AppMetricaTracker.apiKey` (тот же, что `APPMETRICA_API_KEY` в Android; не секрет).
  Окружение `store` = `appstore`.

### Что НЕ собираем

- Рекламный идентификатор (IDFA): модуль `AppMetricaAdSupport` не подключён, `advertisingIdentifierTrackingEnabled = false`,
  запроса App Tracking Transparency нет. Как и в Android: рекламы нет.
- Геолокацию: `locationTracking = false`.
- Автоматический учёт покупок StoreKit: `revenueAutoTrackingEnabled = false` (покупок пока нет).
- Личные данные и содержимое дневника: имена, почту, личные ID, названия своих продуктов, реакции, аллергены, заметки.
- Данные из debug-сборок: `dataSendingEnabled = false`; события видны в Console / `log stream --predicate 'category == "Analytics"'`.

Отличие от Android: SwiftUI-экраны AppMetrica автоматически не видит (в Android — Activity auto-tracking), ANR нет.

### Поля прикорма и онбординга

- `product_type` принимает `catalog`, `custom` или `unknown`. `product_id` — только проверенный публичный ключ из каталога. Имена, идентификаторы и свойства своих продуктов запрещены.
- Для отметок «Аллергия» и «Исключить», снятия отметки и записи реакции ID продукта не передаётся. Значение реакции, симптомы и данные пробы не передаются.
- `onboarding_option_changed` принимает только `feeding_goals` (код цели), `solids_started` (yes/not_yet), `sex` (male/female), `milk_feeding` (breast/formula/mixed). `selected` означает выбор или снятие. Остальные шаги учитываются в воронке показов без значения ответа.
- Действия фоновой синхронизации не пересылают события действий с продуктами. Аналитика пользовательской операции идёт после локального сохранения либо подтверждения сервером.

### Добавить событие

1. Case в `AnalyticsEvent` + имя в `allNames` (и **то же событие в Android**).
2. `Analytics.track(.x)` там, где действие **точно произошло** — в репозитории или модели, не во View.
3. Строка в таблице ниже (и в Android `docs/analytics.md`).
4. Новый тип данных — обновить «Конфиденциальность приложения» в App Store Connect (и анкеты Play/RuStore) **до** выпуска.

## События

| Событие | Когда | Параметры | Где в коде |
|---|---|---|---|
| `COMPLETED_REGISTRATION` | Впервые сохранена анкета на установке, включая гостей | — | iOS |
| `onboarding_option_saved` | Сохранён разрешённый вариант анкеты | `step`, `option` по списку выше | iOS |
| `recipe_meal_saved` | Сохранено блюдо | `meal`, `amount`, `editing` и число отмеченных ингредиентов `ingredients` | iOS |
| `readiness_opened` | Переход к проверке или сохранённому итогу | `source` = `home`, `profile`, `notification` | iOS |
| `readiness_step` | Показ вопроса | `position` от 1 до 6 | iOS |
| `readiness_action` | Действия на главной, в проверке и напоминаниях | `action` = `card_shown`, `edit_profile`, `started`, `edit_started`, `closed`, `save_failed`, `completed`, `result_shown`, `return_home`, `reminder_enabled`, `reminder_disabled`, `notification_posted`, `preparation_shown`, `preparation_opened` | iOS |
| `paywall_closed` | Закрыли предложение без оформления | source | iOS |
| `test_plus_started` | Впервые обнаружен активный временный доступ с данным сроком | — | iOS |
| `test_plus_expired` | Приложение заметило истечение ранее обнаруженного срока | — | iOS |
| `premium_feature_used` | Открыта платная статья, отправлено сообщение с Плюсом, создан PDF или включена синхронизация | feature, access | iOS |
| `premium_feature_locked` | Ограничение при попытке доступа или показ лимита чата | feature | iOS |
| `first_entry_added` | Первая новая запись пробы или блюда на установке | — | iOS |
| `second_feeding_day` | Сохранение новой записи в следующий активный календарный день | — | iOS |
| `first_product_introduced` | Первый переход к введённому продукту благодаря новой пробе | — | iOS |
| `entry_form_opened` | Открыли форму пробы | source | iOS |
| `entry_form_abandoned` | Покинули форму без сохранения и удаления | source | iOS |
| `entry_save_failed` | Запись не сохранилась, включая устаревшее предложение | source | iOS |
| `recommendation_shown` | Видимая рекомендация нового продукта или продолжения | — | iOS |
| `recommendation_opened` | Открыли продукт из рекомендации | — | iOS |
| `article_opened` | Открыли статью | article | iOS |
| `article_read` | Дошли до конца статьи | article | iOS |
| `recipe_opened` | Открыли существующий рецепт | recipe | iOS |
| `catalog_search` | Поиск после паузы 600 мс без текста запроса | — | iOS |
| `catalog_search_empty` | В результате поиска нет продуктов | — | iOS |
| `catalog_filter_used` | Изменили фильтр вручную | filter | iOS |
| `notification_permission_result` | Ответ на системный запрос разрешения | granted | iOS |
| `reminder_enabled` | Повторно включили напоминания о пробах | — | iOS |
| `reminder_sent_onboarding` | Приложение увидело доставленное напоминание об анкете | — | iOS |
| `reminder_opened_onboarding` | Тап открыл незавершённую анкету | — | iOS |
| `reminder_sent` | Приложение увидело доставленное уведомление | kind | iOS |
| `reminder_opened` | Открыли напоминание о пробе | kind | iOS |
| `login_code_requested` | Запросили код входа или привязки | link | iOS |
| `login_code_failed` | Ошибка запроса, повтора или проверки кода | link, stage | iOS |
| `login_code_resent` | Успешный повторный запрос | link | iOS |
| `welcome_shown` | Показан экран приветствия | — | `WelcomeView` |
| `guest_started` | «Продолжить» без регистрации на экране приветствия | — | `AuthRepository.startAnonymous` |
| `login` | Успешный вход по почте и коду | `from_guest`: вход из гостевого аккаунта (дневник и подписки переходят) | `AuthRepository.verifyCode` |
| `email_linked` | Почта привязана к гостевому аккаунту | — | `AuthRepository.verifyLink` |
| `logout` | Выход из аккаунта | — | `AuthRepository.logout` |
| `account_deleted` | Аккаунт удалён (или «Удалить все данные» у гостя) | — | `AuthRepository.deleteAccount` |
| `onboarding_step` | Показ текущего шага анкеты, включая восстановленный | `step` = `feeding_goals` / `solids_started` / `name` / `sex` / `birth` / `known_foods` / `q_known_allergens` / `q_eczema` / `q_family_allergy` / `q_milk_feeding` | `OnboardingStack` |
| `onboarding_back_to_welcome` | «Назад» с первого шага онбординга — снова экран приветствия | — | `AuthRepository.returnToWelcome` |
| `onboarding_preparation_started` | Показали «Готовим рекомендации» | — | `OnboardingPreparation.start` |
| `onboarding_preparation_completed` | Подготовка завершилась | `destination=home` | `OnboardingStore.prepare` |
| `onboarding_completed` | Онбординг ребёнка пройден | `readiness`: `pending` / `started` / `too_early` / `not_yet` / `check` / `ready`; `known_foods`: число отмеченных продуктов из 19, включая дневник. `food_<id>=true` только для выбранных вручную | `OnboardingViewModel.finish` |
| `ready_marked` | Проверка готовности сохранена с результатом «Готов» | — | `ReadinessForm.save` |
| `child_added` | Добавлен ребёнок (в т.ч. в онбординге) | — | `DiaryRepository.saveChild` |
| `feeding_handoff` | Памятка после сохранения | `source` = `after_save`, `action` | iOS |
| `entry_added` | Записана новая проба (экран пробы или быстрая кнопка на главной) | `product_type`, `product_id` публичного каталога, `meal`, `amount`, `source` | `DiaryRepository.addEntry` |
| `product_marked` | Поставлена отметка продукта | `mark`: `known` / `excluded` / `allergy`; `product_type`; `product_id` только для `known` | `DiaryRepository.setMark` |
| `custom_product_added` | Добавлен свой продукт | `product_type: custom` | `CatalogRepository.addCustomProduct` |
| `recommendation_record` | «Записать пробу» внизу главной, когда форма открывается с продуктом из рекомендации (новый или продолжить серию) | — | `HomeView` (`bottomAction`) |
| `recommendation_other` | «Другой» на карточке рекомендации | — | `RecommendationRepository.skip` |
| `stats_opened` | Открыт экран статистики — тап по карточке «N из 100» на главной | — | `StatsView` |
| `diary_exported` | Дневник выгружен в PDF (файл готов, открыт лист «Поделиться») | `photos`: `none` / `reactions` / `all` — какие фото проб в отчёте (`none` и когда фото нет) | `ProfileView.exportDiary` |
| `entry_photo_added` | К пробе прикреплено фото (из галереи) — по событию на фото, при сохранении пробы (брошенный черновик не считается) | — | `EntryViewModel.save` |
| `child_photo_set` | Ребёнку поставлено новое фото (редактор или онбординг) | — | `DiaryRepository.saveChild` |
| `custom_product_photo_set` | Своему продукту поставлено новое фото | `product_type: custom` | `CatalogRepository.add/updateCustomProduct` |
| `network_blocked_shown` | Показан блокирующий экран «Нет доступа к интернету» (запрет сети для приложения) | — | `NetworkAccessMonitor` |
| `paywall_skipped` | Переход на Главную после анкеты без оплаты | `reason` — unavailable, active или test | `OnboardingViewModel.finish` |
| `paywall_opened` | Открыта шторка Плюса | source | `PlusSheet` |
| `purchase_started` | Нажата кнопка оформления подписки (на iOS пока нет) | `product`: ID тарифа | — |
| `purchase_completed` | Магазин подтвердил покупку (на iOS пока нет) | `product`: ID тарифа | — |
| `purchase_failed` | Оплата не прошла, отмена не считается (на iOS пока нет) | `product`: ID тарифа | — |
| `restore_tapped` | «Восстановить покупки» / «Проверить снова» (на iOS пока нет) | — | — |

| `diary_sync_enabled` | Подключение дневника подтверждено и сохранено на устройстве | — | `DiarySync` |
| `diary_sync_disabled` | Сервер подтвердил удаление облачной копии | — | `DiarySync` |
| `device_sessions_opened` | Открыт список устройств из профиля | — | `Profile` |
| `device_session_revoked` | Сервер подтвердил отзыв активной сессии | — | `Devices` |
| `theme_changed` | Сохранён новый режим оформления | `mode`: `system` / `light` / `dark` | `Settings` |
| `legal_document_opened` | Открыт документ из настроек | `document`: `privacy` / `terms` | `Settings` |
| `assistant_source_opened` | Открыт источник из ИИ-чата | — | `AssistantChat` |
| `assistant_retried` | Принята повторная отправка вопроса | — | `AssistantChat` |
| `assistant_feedback_tapped` | Применено нажатие оценки ответа, включая снятие оценки | `vote`: `like` / `dislike` | `AssistantViewModel` |

| `assistant_opened` | Открыт чат из приложения | `source`: `tabs` / `product` / `settings` | `AssistantChat` |
| `assistant_history_opened` | Открыта история бесед | — | `AssistantChat` |
| `assistant_chat_created` | Сохранена беседа с первым вопросом | — | `AssistantChat` |
| `assistant_chat_selected` | Пользователь переключился на другую беседу из истории | — | `AssistantChat` |
| `assistant_chat_deleted` | Беседа удалена из истории | — | `AssistantChat` |
| `assistant_message_sent` | Первичная отправка вопроса принята приложением | — | `AssistantChat` |
| `assistant_reply_received` | Ответ получен и сохранён | — | `AssistantChat` |
| `assistant_request_failed` | Запрос в ИИ-чат завершился ошибкой | `reason`: `network` / `quota` / `auth` / `server` / `other` | `AssistantChat` |
| `assistant_request_stopped` | Пользователь остановил выполняющийся запрос | — | `AssistantChat` |
| `assistant_answer_copied` | Ответ скопирован | — | `AssistantChat` |
| `assistant_share_opened` | Открыто системное меню «Поделиться» | — | `AssistantChat` |
| `device_sessions_failed` | Не удалось загрузить список устройств или завершить сеанс | `operation`: `list` / `revoke` | `Devices` |

| `entry_updated` | Проба сохранена после редактирования | `product_type`, `product_id` публичного каталога | `DiaryRepository` |
| `entry_deleted` | Проба удалена | `product_type`, `product_id` публичного каталога | `DiaryRepository` |
| `entry_reaction_changed` | Изменена реакция в сохранённой пробе | `product_type`; значение реакции и ID отсутствуют | `DiaryRepository` |
| `product_opened` | Открыта карточка продукта | `product_type`, `product_id` публичного каталога | `ProductView / ProductScreen` |
| `product_favorite_changed` | Изменено избранное продукта | `product_type`, `product_id` публичного каталога, `liked` | `DiaryRepository` |
| `product_mark_removed` | Снята ручная отметка продукта | `product_type`; ID отсутствует | `DiaryRepository` |
| `custom_product_deleted` | Свой продукт удалён | `product_type: custom` | `CatalogRepository` |
| `onboarding_option_changed` | Выбран или снят допустимый вариант анкеты | `step`, `option`, `selected` для целей, знакомства с прикормом, пола, типа питания | `OnboardingViewModel` |

Автоматически: сессии, падения, версия и сборка приложения, окружение `store` = `appstore`.

Доставку считаем один раз при показе в приложении, открытии или обнаружении уведомления в центре уведомлений. Если пользователь смахнул его до открытия приложения, iOS может не предоставить данные о доставке.
