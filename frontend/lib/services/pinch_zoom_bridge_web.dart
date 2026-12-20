import 'dart:js_interop';

typedef PinchZoomCancel = void Function();

@JS('_registerPinchZoomListener')
external void _registerPinchZoomListener(JSFunction callback);

@JS('_unregisterPinchZoomListener')
external void _unregisterPinchZoomListener(JSFunction callback);

PinchZoomCancel listenPinchZoom(void Function(double deltaY) onZoom) {
  final jsCallback = ((JSNumber deltaY) {
    onZoom(deltaY.toDartDouble);
  }).toJS;
  _registerPinchZoomListener(jsCallback);
  return () => _unregisterPinchZoomListener(jsCallback);
}
