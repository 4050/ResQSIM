{{flutter_js}}
{{flutter_build_config}}

// Свой загрузчик:
// - без serviceWorkerSettings: устаревший service worker Flutter не регистрируем,
//   офлайн обеспечивает наш sw.js (Workbox), его регистрирует index.html;
// - canvasKitVariant "full": все браузеры грузят один и тот же CanvasKit,
//   поэтому в офлайн-кэш нужно положить только его, а не все варианты движка.
_flutter.loader.load({
  config: {
    canvasKitVariant: "full",
  },
});
