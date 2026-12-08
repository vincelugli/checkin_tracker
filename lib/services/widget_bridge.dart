import 'package:checkin_track/models/checkin_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

abstract class WidgetBridge {
  static const String appGroupId = 'group.com.checkintrack.app';
  static const String snapshotStorageKey = 'checkin_widget_snapshot';
  static const String iOSWidgetKind = 'CheckInWidget';
  static const String androidQualifiedProvider =
      'com.checkintrack.checkin_track.CheckInWidgetProvider';

  Future<void> initialize();

  Future<void> publishSnapshot(WidgetSnapshot snapshot);

  Future<bool> canPinWidget();

  Future<void> requestPinWidget();
}

class HomeWidgetBridge implements WidgetBridge {
  bool get _supportsNativeWidgets =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> initialize() async {
    if (!_supportsNativeWidgets) {
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        await HomeWidget.setAppGroupId(WidgetBridge.appGroupId);
      } on PlatformException catch (error) {
        debugPrint('HomeWidget.setAppGroupId failed: $error');
      } on MissingPluginException catch (error) {
        debugPrint('HomeWidget plugin unavailable: $error');
      }
    }
  }

  @override
  Future<void> publishSnapshot(WidgetSnapshot snapshot) async {
    if (!_supportsNativeWidgets) {
      return;
    }
    try {
      await HomeWidget.saveWidgetData<String>(
        WidgetBridge.snapshotStorageKey,
        snapshot.toJsonString(),
      );
      await HomeWidget.updateWidget(
        iOSName: WidgetBridge.iOSWidgetKind,
        androidName: 'CheckInWidgetProvider',
        qualifiedAndroidName: WidgetBridge.androidQualifiedProvider,
      );
    } on PlatformException catch (error) {
      debugPrint('HomeWidget.publishSnapshot failed: $error');
    } on MissingPluginException catch (error) {
      debugPrint('HomeWidget plugin unavailable: $error');
    }
  }

  @override
  Future<bool> canPinWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      return (await HomeWidget.isRequestPinWidgetSupported()) ?? false;
    } on PlatformException catch (error) {
      debugPrint('HomeWidget.isRequestPinWidgetSupported failed: $error');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> requestPinWidget() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await HomeWidget.requestPinWidget(
        androidName: 'CheckInWidgetProvider',
        qualifiedAndroidName: WidgetBridge.androidQualifiedProvider,
      );
    } on PlatformException catch (error) {
      debugPrint('HomeWidget.requestPinWidget failed: $error');
    } on MissingPluginException catch (error) {
      debugPrint('HomeWidget plugin unavailable: $error');
    }
  }
}
