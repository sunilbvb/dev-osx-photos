import 'dart:js_interop';

typedef PinchZoomCancel = void Function();
typedef PinchZoomCallback = void Function(double deltaY, double clientX, double clientY);

@JS('_registerPinchZoomListener')
external void _registerPinchZoomListener(JSFunction callback);

@JS('_unregisterPinchZoomListener')
external void _unregisterPinchZoomListener(JSFunction callback);

PinchZoomCancel listenPinchZoom(PinchZoomCallback onZoom) {
  final jsCallback = ((JSNumber deltaY, JSNumber clientX, JSNumber clientY) {
    onZoom(deltaY.toDartDouble, clientX.toDartDouble, clientY.toDartDouble);
  }).toJS;
  _registerPinchZoomListener(jsCallback);
  return () => _unregisterPinchZoomListener(jsCallback);
}
