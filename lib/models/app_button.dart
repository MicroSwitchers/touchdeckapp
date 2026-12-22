import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../constants.dart';

/// A single app button with its phrases, audio, color, position, and scale.
class AppButton {
  final String id;
  String label;
  List<String> phrases;
  List<bool> hasAudio;
  ButtonColorDef color;
  Offset position; // percentage-based (0–100)
  double scale;
  int phraseIndex;
  bool blockWhilePlaying;

  AppButton({
    required this.id,
    this.label = '',
    List<String>? phrases,
    List<bool>? hasAudio,
    ButtonColorDef? color,
    Offset? position,
    this.scale = 1.0,
    this.phraseIndex = 0,
    this.blockWhilePlaying = false,
  }) : phrases = [...?phrases],
       hasAudio = [...?hasAudio],
       color = color ?? kColors[0],
       position = position ?? const Offset(50, 50) {
    // The two lists are indexed together, so they must always match.
    if (this.phrases.isEmpty) this.phrases.add('');
    while (this.hasAudio.length < this.phrases.length) {
      this.hasAudio.add(false);
    }
    this.hasAudio.length = this.phrases.length;
    if (phraseIndex < 0 || phraseIndex >= this.phrases.length) phraseIndex = 0;
  }

  /// Phrase numbers that have something to say.
  List<int> get filledSlots => [
    for (var i = 0; i < phrases.length; i++)
      if (hasAudio[i] || phrases[i].trim().isNotEmpty) i,
  ];

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'phrases': phrases,
    'hasAudio': hasAudio,
    'color': color.toJson(),
    'posX': position.dx,
    'posY': position.dy,
    'scale': scale,
    'phraseIndex': phraseIndex,
    'blockWhilePlaying': blockWhilePlaying,
  };

  factory AppButton.fromJson(Map<String, dynamic> json) {
    return AppButton(
      id: json['id'] as String? ?? const Uuid().v4(),
      label: json['label'] as String? ?? '',
      phrases: (json['phrases'] as List<dynamic>?)?.cast<String>() ?? [''],
      hasAudio: (json['hasAudio'] as List<dynamic>?)?.cast<bool>(),
      color: json['color'] != null
          ? ButtonColorDef.fromJson(json['color'] as Map<String, dynamic>)
          : kColors[0],
      position: Offset(
        (json['posX'] as num?)?.toDouble() ?? 50,
        (json['posY'] as num?)?.toDouble() ?? 50,
      ),
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      phraseIndex: (json['phraseIndex'] as num?)?.toInt() ?? 0,
      blockWhilePlaying: json['blockWhilePlaying'] as bool? ?? false,
    );
  }

  static String encodeList(List<AppButton> buttons) =>
      jsonEncode(buttons.map((b) => b.toJson()).toList());

  static List<AppButton> decodeList(String jsonStr) {
    final list = jsonDecode(jsonStr) as List<dynamic>;
    return list
        .map((e) => AppButton.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
