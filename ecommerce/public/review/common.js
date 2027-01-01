// Shared helpers for the four review pages (and later the product page).
// Loaded before each page's own script.js.

// Send the user to the login page if not logged in, and show the
// username in the navbar. Returns the token, or null if redirecting.
function initPage() {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return null;
  }
  document.getElementById("navUsername").textContent =
    localStorage.getItem("username") || "User";
  return token;
}

// Call our API with the login token attached.
// Returns { ok, data } where data is the JSON the server sent back.
async function api(method, url, body) {
  const options = {
    method,
    headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
  };
  if (body) {
    options.headers["Content-Type"] = "application/json";
    options.body = JSON.stringify(body);
  }
  const res = await fetch(url, options);

  // 401/403 from verifyToken = missing or expired login -> log in again
  if (res.status === 401 || res.status === 403) {
    localStorage.clear();
    window.location.href = "/auth/login";
    return { ok: false, data: {} };
  }
  const data = await res.json();
  return { ok: res.ok && data.success, data };
}

// Show a success / error message in the #message box
function showMessage(text, type) {
  const el = document.getElementById("message");
  el.textContent = text;
  el.className = `message ${type}`;
}

// A message that survives a redirect (shown once on the next page)
function setFlash(text) {
  sessionStorage.setItem("flash", text);
}
function showFlash() {
  const text = sessionStorage.getItem("flash");
  if (text) {
    showMessage(text, "success");
    sessionStorage.removeItem("flash");
  }
}

// Make user-typed text safe to put inside HTML (stops <script> injection)
function escapeHtml(text) {
  return String(text ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

// 4 -> ★★★★☆
function stars(rating) {
  const n = Number(rating) || 0;
  return "★".repeat(n) + "☆".repeat(5 - n);
}

// ISO date from the server -> local date and time, e.g. 11/12/2026, 4:30:16 pm
function formatDate(value) {
  return value ? new Date(value).toLocaleString() : "-";
}

// Read ?reviewId=6 from the address bar
function getQueryParam(name) {
  return new URLSearchParams(window.location.search).get(name);
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
