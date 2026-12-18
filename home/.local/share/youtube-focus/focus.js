// Feeds and recommendations are blocked before this hour (local time). Evening is free.
const EVENING_START = 18;
// Paths that are pure scrolling. Redirected to search-only home during the day.
const FEED_PATHS = ["/feed/trending", "/feed/explore", "/gaming", "/feed/storefront"];

const isDay = () => new Date().getHours() < EVENING_START;

function tick() {
  const day = isDay();
  document.documentElement.classList.toggle("ytf-block", day);
  if (!day) return;

  const p = location.pathname;
  const short = p.match(/^\/shorts\/([\w-]+)/);
  if (short) return location.replace("/watch?v=" + short[1]); // a short you were sent: watch it once, no swiping
  if (FEED_PATHS.some(f => p.startsWith(f))) return location.replace("/");

  // Autoplay chains you into the next video. Switch it off.
  const auto = document.querySelector('.ytp-autonav-toggle-button[aria-checked="true"]');
  if (auto) auto.click();
}

tick();
setInterval(tick, 500); // YouTube is a SPA; polling catches in-app navigation and the 18:00 switch
