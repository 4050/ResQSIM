// Генерация service worker для офлайн-работы.
// Flutter больше не создаёт его сам, поэтому кэш собираем Workbox.
// Запуск после `flutter build web`: npx workbox-cli generateSW workbox-config.cjs
module.exports = {
  globDirectory: 'build/web/',
  // Только то, что реально грузит приложение. Варианты движка skwasm/chromium/
  // webparagraph/wimp не нужны: web/flutter_bootstrap.js всегда выбирает
  // полный CanvasKit. Иначе в кэш попало бы ~40 МБ вместо ~10.
  globPatterns: [
    'index.html',
    'manifest.json',
    'version.json',
    'favicon.png',
    'flutter.js',
    'flutter_bootstrap.js',
    'main.dart.js',
    'canvaskit/canvaskit.js',
    'canvaskit/canvaskit.wasm',
    'assets/**/*',
    'icons/*.png',
  ],
  // Лицензии сторонних пакетов грузятся только по запросу, в кэш не кладём.
  globIgnores: ['assets/NOTICES'],
  // CanvasKit весит около 7 МБ без сжатия — поднимаем лимит, иначе он не попадёт в кэш.
  maximumFileSizeToCacheInBytes: 15 * 1024 * 1024,
  swDest: 'build/web/sw.js',
  navigateFallback: 'index.html',
  skipWaiting: true,
  clientsClaim: true,
  cleanupOutdatedCaches: true,
};
