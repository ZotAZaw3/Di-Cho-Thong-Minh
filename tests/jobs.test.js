import { describe, expect, it } from 'vitest';
import { dailyTime, missedDailyRun } from '../src/jobs/index.js';

const tz = 'Asia/Ho_Chi_Minh'; // UTC+7

describe('quét bù job nhắc hạn khi server khởi động', () => {
  it('đọc giờ từ cron hằng ngày', () => {
    expect(dailyTime('0 8 * * *')).toEqual({ hour: 8, minute: 0 });
    expect(dailyTime('30 7 * * *')).toEqual({ hour: 7, minute: 30 });
    expect(dailyTime('*/5 * * * *')).toBeNull();
  });

  it('khởi động trước 8:00 giờ Việt Nam thì không quét', () => {
    expect(missedDailyRun('0 8 * * *', tz, new Date('2026-12-20T00:59:00Z'))).toBe(false); // 7:59
  });

  it('khởi động từ 8:00 trở đi thì quét bù', () => {
    expect(missedDailyRun('0 8 * * *', tz, new Date('2026-12-20T01:00:00Z'))).toBe(true); // 8:00
    expect(missedDailyRun('0 8 * * *', tz, new Date('2026-12-20T14:00:00Z'))).toBe(true); // 21:00
  });

  it('cron không phải hằng ngày thì không quét bù', () => {
    expect(missedDailyRun('0 */6 * * *', tz, new Date('2026-12-20T14:00:00Z'))).toBe(false);
  });
});
