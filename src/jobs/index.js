import cron from 'node-cron';
import { env } from '../config/env.js';
import { runExpiryReminder } from './expiryReminder.js';
import { runNotificationDispatcher } from './notificationDispatcher.js';

// Hẹn giờ các job trong cùng container với API (một service `api`, xem docker-compose.yml).
// Mỗi job không chạy chồng lên lần trước.
function guarded(name, fn) {
  let running = false;
  return async () => {
    if (running) return;
    running = true;
    try {
      const result = await fn();
      if (result && (typeof result === 'number' ? result > 0 : Object.keys(result).length > 0)) {
        console.log(`[job:${name}]`, result);
      }
    } catch (err) {
      console.error(`[job:${name}] lỗi:`, err.message);
    } finally {
      running = false;
    }
  };
}

const schedule = (name, expression, run) => cron.schedule(expression, run, { timezone: env.APP_TIME_ZONE, name });

/** Giờ chạy của biểu thức cron hằng ngày dạng "phút giờ * * *"; dạng khác trả null. */
export function dailyTime(expression) {
  const m = /^(\d{1,2})\s+(\d{1,2})\s+\*\s+\*\s+\*$/.exec(expression.trim());
  return m ? { hour: Number(m[2]), minute: Number(m[1]) } : null;
}

/**
 * Đã qua giờ quét hôm nay (theo múi giờ của app) chưa.
 * Server miễn phí (Render) ngủ khi không ai dùng nên dễ lỡ lượt 8:00: khởi động sau giờ đó thì quét bù.
 * Quét lại trong ngày không tạo thông báo trùng (khóa notifications_dedup_key theo món, người, loại, ngày).
 */
export function missedDailyRun(expression, timeZone, now = new Date()) {
  const at = dailyTime(expression);
  if (!at) return false;
  const parts = new Intl.DateTimeFormat('en-GB', { timeZone, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(now);
  const get = (type) => Number(parts.find((p) => p.type === type).value);
  return get('hour') * 60 + get('minute') >= at.hour * 60 + at.minute;
}

export function startJobs() {
  const expiry = guarded('expiryReminder', runExpiryReminder);
  const tasks = [
    schedule('expiryReminder', env.EXPIRY_CRON, expiry),
    schedule('notificationDispatcher', env.DISPATCH_CRON, guarded('notificationDispatcher', runNotificationDispatcher)),
  ];
  if (missedDailyRun(env.EXPIRY_CRON, env.APP_TIME_ZONE)) expiry();
  return tasks;
}
