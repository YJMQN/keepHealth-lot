import hilog from '@ohos.hilog';

const DOMAIN: number = 0x0B001;
const TAG: string = 'KangBanLot';

export class Logger {
  static info(message: string, ...args: Object[]): void {
    hilog.info(DOMAIN, TAG, '%{public}s', message + args.map((v: Object) => JSON.stringify(v)).join(' '));
  }

  static warn(message: string, ...args: Object[]): void {
    hilog.warn(DOMAIN, TAG, '%{public}s', message + args.map((v: Object) => JSON.stringify(v)).join(' '));
  }

  static error(message: string, ...args: Object[]): void {
    hilog.error(DOMAIN, TAG, '%{public}s', message + args.map((v: Object) => JSON.stringify(v)).join(' '));
  }
}
