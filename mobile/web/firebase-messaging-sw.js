/* eslint-disable no-undef */
/**
 * Firebase Cloud Messaging Service Worker cho BarberSmart Flutter Web.
 * - Tương thích với Flutter Service Worker (`flutter_bootstrap.js`).
 * - Nhận cấu hình Firebase Web app qua query string khi đăng ký từ `FcmService`,
 *   không chứa secret hay giá trị giả.
 * - Hiển thị Web Push notification khi tab ở trạng thái background và điều hướng
 *   về trang phù hợp khi người dùng click vào thông báo trên Chrome.
 */

importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

(function initBarberSmartSw() {
  try {
    const params = new URL(self.location.href).searchParams;
    const apiKey = (params.get('apiKey') || '').trim();
    const appId = (params.get('appId') || '').trim();
    const projectId = (params.get('projectId') || 'barbersmart-e49cf').trim();
    const messagingSenderId = (params.get('messagingSenderId') || '754540768306').trim();
    const authDomain = (params.get('authDomain') || 'barbersmart-e49cf.firebaseapp.com').trim();
    const storageBucket = (params.get('storageBucket') || 'barbersmart-e49cf.firebasestorage.app').trim();
    const measurementId = (params.get('measurementId') || '').trim();

    if (!apiKey || !appId) {
      return;
    }

    if (!firebase.apps.length) {
      firebase.initializeApp({
        apiKey,
        appId,
        projectId,
        messagingSenderId,
        authDomain,
        storageBucket,
        ...(measurementId ? { measurementId } : {}),
      });
    }

    const messaging = firebase.messaging();
    messaging.onBackgroundMessage((payload) => {
      const notif = payload.notification || {};
      const data = payload.data || {};
      const title = notif.title || 'BarberSmart';
      const options = {
        body: notif.body || '',
        icon: notif.icon || '/icons/Icon-192.png',
        badge: '/icons/Icon-192.png',
        data: data,
      };
      self.registration.showNotification(title, options);
    });
  } catch (_) {}
})();

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = (event.notification && event.notification.data) || {};
  let targetHash = '/#/notifications';
  if (data.type === 'CHAT_MESSAGE' && data.roomId) {
    targetHash = `/#/chat/${data.roomId}`;
  } else if (data.type === 'SHOP_APPROVAL' && data.approved === 'true') {
    targetHash = '/#/?tab=2';
  }

  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((windowClients) => {
      for (const client of windowClients) {
        if ('focus' in client) {
          client.focus();
          if ('navigate' in client) {
            client.navigate(targetHash).catch(() => {});
          }
          return;
        }
      }
      if (clients.openWindow) {
        return clients.openWindow(targetHash);
      }
    })
  );
});
