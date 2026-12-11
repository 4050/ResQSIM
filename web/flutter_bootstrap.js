{{flutter_js}}
{{flutter_build_config}}

// Custom loader:
// - no serviceWorkerSettings: Flutter's deprecated service worker is not
//   registered; offline is handled by our sw.js (Workbox), registered in index.html;
// - canvasKitVariant "full": every browser loads the same CanvasKit, so only
//   that one engine variant has to be in the offline cache.
_flutter.loader.load({
  config: {
    canvasKitVariant: "full",
  },
});
