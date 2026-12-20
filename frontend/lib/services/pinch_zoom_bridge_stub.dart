typedef PinchZoomCancel = void Function();

PinchZoomCancel listenPinchZoom(void Function(double deltaY) onZoom) => () {};
