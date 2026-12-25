import { DeviceSettings } from './Preferences';

/**
 * 适老化无障碍样式辅助：大字体 / 高对比度统一适配圆形表盘与小屏手环。
 * 所有关键按钮触控高度不低于 48vp，避免长辈误触与看不清。
 */
export class Accessibility {
  static readonly MIN_TOUCH_HEIGHT: number = 48;

  static scale(settings: DeviceSettings, base: number): number {
    return settings.largeText ? Math.round(base * 1.25) : base;
  }

  static titleSize(settings: DeviceSettings): number {
    return Accessibility.scale(settings, 19);
  }

  static bodySize(settings: DeviceSettings): number {
    return Accessibility.scale(settings, 14);
  }

  static captionSize(settings: DeviceSettings): number {
    return Accessibility.scale(settings, 12);
  }

  static buttonHeight(settings: DeviceSettings): number {
    return settings.largeText ? 60 : Accessibility.MIN_TOUCH_HEIGHT;
  }

  static surfaceColor(settings: DeviceSettings): string {
    return settings.highContrast ? '#FF000000' : '#FFFFFFFF';
  }

  static primaryTextColor(settings: DeviceSettings): string {
    return settings.highContrast ? '#FFFFFFFF' : '#FF1A2B2B';
  }

  static secondaryTextColor(settings: DeviceSettings): string {
    return settings.highContrast ? '#FFE6E6E6' : '#FF5A6B6B';
  }
}
