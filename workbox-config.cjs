// Service worker generation for offline use.
// Flutter no longer generates one, so Workbox builds the cache.
// Run after `flutter build web`: npx workbox-cli generateSW workbox-config.cjs
module.exports = {
  globDirectory: 'build/web/',
  // Only what the app actually loads. The skwasm/chromium/webparagraph/wimp
  // engine variants are not needed: web/flutter_bootstrap.js always picks the
  // full CanvasKit. Otherwise ~40 MB would be cached instead of ~9.
  globPatterns: [
    'index.html',
    'manifest.json',
    'version.json',
    'favicon.png',
    'flutter.js',
    'flutter_bootstrap.js',
    'main.dart.js',
    'qr.js', 'connectivity.js',
    'vendor/qr.min.js',
    'canvaskit/canvaskit.js',
    'canvaskit/canvaskit.wasm',
    'assets/**/*',
    'icons/*.png',
  ],
  // Third-party licenses load only on demand; keep them out of the cache.
  globIgnores: ['assets/NOTICES'],
  // CanvasKit is ~7 MB uncompressed; raise the limit so it gets cached.
  maximumFileSizeToCacheInBytes: 15 * 1024 * 1024,
  swDest: 'build/web/sw.js',
  navigateFallback: 'index.html',
  // The landing page is a separate site: without this, a device that already
  // has the app installed would get the app instead of /about/.
  navigateFallbackDenylist: [/^\/about(\/|$)/],
  skipWaiting: true,
  clientsClaim: true,
  cleanupOutdatedCaches: true,
};
