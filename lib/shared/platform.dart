import 'package:flutter/foundation.dart';

/// iOS has another way to do some things, and some it cannot do yet.
bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;
