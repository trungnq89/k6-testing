import http from 'k6/http';
import { check, sleep } from 'k6';
import { htmlReport } from 'https://raw.githubusercontent.com/benc-uk/k6-reporter/main/dist/bundle.js';
import { textSummary } from 'https://jslib.k6.io/k6-summary/0.0.1/index.js';

export const options = {
  stages: [
    { duration: '10s', target: 50 },  // Ramp up to 50
    { duration: '20s', target: 100 }, // Peak at 100
    { duration: '10s', target: 0 },   // Ramp down
  ],
  thresholds: {
    http_req_duration: ['p(95)<1000'], // Increased slightly for high load
    http_req_failed: ['rate<0.05'],    // 5% failure tolerance for 1k users
  },
  tags: {
    node_id: __ENV.NODE_ID || 'local',
  },
};

const BASE_URL = 'https://www.saucedemo.com';

export default function () {
  const params = {
    headers: {
      'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0.0.0 Safari/537.36',
    },
    redirects: 2,
  };

  // 1. Visit Home Page
  http.get(BASE_URL, params);

  // 2. Simulate Login by setting the session cookie
  const jar = http.cookieJar();
  jar.set(BASE_URL, 'session-username', 'standard_user');

  // 3. Access Inventory Page
  // SauceDemo's SPA routing often uses /?/inventory.html
  const res = http.get(`${BASE_URL}/?/inventory.html`, params);
  
  // 4. Validate
  check(res, {
    'is status 200': (r) => r.status === 200,
    'contains Swag Labs': (r) => r.body.includes('Swag Labs'),
  });

  sleep(1);
}

export function handleSummary(data) {
  return {
    'summary.html': htmlReport(data),
    stdout: textSummary(data, { indent: ' ', enableColors: true }),
  };
}
