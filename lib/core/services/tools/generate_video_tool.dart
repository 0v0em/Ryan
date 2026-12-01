import '../../../utils/kelivo_file_uri.dart';
import '../../models/message_part.dart';

abstract final class GenerateVideoTool {
  static const name = 'generate_video';
  static const attachmentKey = 'generatedVideo';

  static Map<String, dynamic> definition(List<int> referenceCounts) {
    final min = referenceCounts.first;
    final max = referenceCounts.last;
    return {
      'type': 'function',
      'function': {
        'name': name,
        'description':
            'Generate a video for the user in the current conversation. '
            'Use when the user requests a video, an animation, or asks to animate an image. '
            'Write the generation prompt yourself from the conversation. '
            'The finished video displays automatically in the chat and is saved in Creation.',
        'parameters': {
          'type': 'object',
          'properties': {
            'prompt': {
              'type': 'string',
              'description':
                  'Describe the scene, subjects, motion, camera movement, and visual style.',
            },
            if (max > 0)
              'image_ids': {
                'type': 'array',
                'items': {'type': 'string'},
                'minItems': min,
                'maxItems': max,
                'description':
                    'Use exact img_ identifiers for reference images in frame order. '
                    'Supported reference counts: ${referenceCounts.join(', ')}.',
              },
          },
          'required': ['prompt', if (min > 0) 'image_ids'],
          'additionalProperties': false,
        },
      },
    };
  }

  static FilePart? attachment(Map<String, dynamic>? metadata, String batchKey) {
    final payload = metadata?[attachmentKey];
    final batch = metadata?[batchKey];
    if (payload is! String || batch is! String) return null;
    try {
      final part = FilePart.fromPayload(payload);
      return !part.unavailable &&
              part.mime?.startsWith('video/') == true &&
              KelivoFileUri.isGenerationFile(part.uri, batch)
          ? part
          : null;
    } on FormatException {
      return null;
    }
  }
}
