abstract final class AppBrand {
  static const name = String.fromEnvironment(
    'RYAN_APP_NAME',
    defaultValue: 'Ryan',
  );

  static const isVio = name == 'Ryan' || name == 'vio';

  static String displayText(String text) => isVio
      ? text
            .replaceAll('Ryan', name)
            .replaceAll('@kelivo/fetch', '@ryan/fetch')
      : text;

  static const iconAsset = isVio
      ? 'assets/vio_app_icon.png'
      : 'assets/app_icon.png';
}
