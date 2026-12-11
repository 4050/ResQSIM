# ResQSim

Учебный симулятор монитора пациента для iPad. Flutter Web, работает как PWA без интернета.

> **Не медицинское изделие.** Только для обучения. На экране всегда метка «УЧЕБНЫЙ РЕЖИМ · SIMULATION».

## Что есть сейчас (неделя 1)

Тестовый экран, чтобы проверить Flutter Web на настоящем iPad:

- бегущие ЭКГ (синусовый ритм) и пульсовая волна SpO2 со стирающей полосой;
- кнопки ЧСС ±10, новая частота включается со следующего комплекса;
- счётчик кадров в секунду (цель — стабильные 60);
- звук на каждый QRS (включается кнопкой: Safari требует касания);
- «Не гасить экран» (Wake Lock; в PWA на iPad нужна iPadOS 18.4+);
- статус офлайн-кэша и режима запуска (браузер / PWA).

## Запуск на компьютере

```bash
flutter pub get
flutter run -d chrome              # разработка с горячей перезагрузкой
flutter test                       # тесты генераторов кривых
```

Посмотреть на iPad в той же Wi‑Fi (без офлайна, т.к. service worker требует HTTPS):

```bash
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
# на iPad открыть http://<IP компьютера>:8080
```

## Сборка с офлайн-режимом

```bash
flutter build web --release --no-web-resources-cdn
rm -f build/web/flutter_service_worker.js
npx workbox-cli@7 generateSW workbox-config.cjs
```

- `--no-web-resources-cdn` кладёт движок CanvasKit внутрь сборки.
- `web/flutter_bootstrap.js` всегда выбирает полный CanvasKit и не регистрирует устаревший service worker Flutter.
- `workbox-config.cjs` кэширует только нужные файлы: около 9 МБ без сжатия, около 3,7 МБ по сети.
- Шрифт Roboto (Apache 2.0) лежит в `assets/fonts`, чтобы Flutter не ходил за шрифтами в интернет. Не используйте в интерфейсе символы, которых нет в Roboto (эмодзи, ♥): за ними Flutter полезет в сеть.

## Выкладка на Cloudflare Pages (бесплатно)

GitHub Actions (`.github/workflows/deploy.yml`) на каждый push в `main` запускает анализ, тесты, сборку и выкладку.

Один раз настроить:

1. Зарегистрироваться на [dash.cloudflare.com](https://dash.cloudflare.com) (бесплатный план).
2. Workers & Pages → Create → Pages → **Direct Upload**, имя проекта `resqsim`. Загрузить можно любой пустой файл, дальше выкладывает Actions.
3. My Profile → API Tokens → Create Token → шаблон **Edit Cloudflare Workers** (или свой с правом *Cloudflare Pages: Edit*).
4. В репозитории GitHub: Settings → Secrets and variables → Actions → добавить `CLOUDFLARE_API_TOKEN` и `CLOUDFLARE_ACCOUNT_ID` (ID аккаунта виден справа на главной Cloudflare).

Без секретов сборка и тесты всё равно проходят, шаг выкладки просто пропускается.

## Установка на iPad

1. При наличии интернета открыть `https://resqsim.pages.dev` в Safari.
2. «Поделиться» → «На экран Домой».
3. Запустить с иконки, дождаться «офлайн: готово» в правом верхнем углу.
4. Включить авиарежим и запустить снова — должно работать.
5. Для занятий: «Гид-доступ» в настройках универсального доступа.

## Чек-лист проверки на iPad (неделя 1)

- [ ] Время от касания иконки до кривых: ___ с
- [ ] Кадры в секунду: ___ (цель 60)
- [ ] Запуск в авиарежиме работает
- [ ] Звук пищит на каждый QRS после «Звук: вкл»
- [ ] «Не гасить экран» срабатывает в PWA
- [ ] Модель iPad и версия iPadOS: ___

Если на самом слабом учебном iPad тормозит или не стартует офлайн — переходим на план на TypeScript.

## Структура

```
lib/
  engine/     чистый Dart без Flutter: генераторы кривых, потом состояние пациента и сценарии
  ui/         виджеты монитора (бегущая кривая на CustomPainter)
  platform/   мостик к браузеру: звук, Wake Lock, офлайн-статус
  main.dart   тестовый экран недели 1
test/         unit-тесты движка
web/          index.html, загрузчик, манифест PWA, заголовки Cloudflare
```
