typedef PinchZoomCancel = void Function();
typedef PinchZoomCallback = void Function(double deltaY, double clientX, double clientY);

PinchZoomCancel listenPinchZoom(PinchZoomCallback onZoom) => () {};
