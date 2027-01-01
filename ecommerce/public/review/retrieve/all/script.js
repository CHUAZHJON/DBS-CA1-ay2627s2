// My Reviews page: /review/retrieve/all
// Calls GET /api/review/retrieve/all -> get_reviews function

document.addEventListener("DOMContentLoaded", () => {
  if (!initPage()) return;
  showFlash();      // e.g. "Review updated successfully." after a redirect
  loadReviews();
});

async function loadReviews() {
  const list = document.getElementById("reviewList");
  const countEl = document.getElementById("reviewCount");

  try {
    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (!ok) {
      showMessage(data.message, "error");
      return;
    }

    const reviews = data.reviews;
    countEl.textContent = `You have written ${reviews.length} review${reviews.length === 1 ? "" : "s"}`;

    if (reviews.length === 0) {
      list.innerHTML = `
        <div class="card empty-state">
          <p>You haven't written any reviews yet.</p>
          <p><a href="/product/retrieve">Browse products</a> to review something you have bought.</p>
        </div>`;
      return;
    }

    list.innerHTML = reviews.map((r) => `
      <div class="card review-card">
        <h3>Review ID: ${r.reviewId}</h3>
        <div class="review-field"><span class="label">Product Name:</span> ${escapeHtml(r.productName)}</div>
        <div class="review-field"><span class="label">Rating:</span> <span class="stars">${stars(r.rating)}</span></div>
        <div class="review-field"><span class="label">Review Text:</span> ${escapeHtml(r.reviewText)}</div>
        <div class="review-field"><span class="label">Last Updated:</span> ${formatDate(r.updatedAt)}</div>
        <div class="muted">💬 ${r.commentCount} comment${Number(r.commentCount) === 1 ? "" : "s"}</div>
        <div class="actions">
          <a class="btn" href="/review/update?reviewId=${r.reviewId}">Update</a>
          <a class="btn btn-danger" href="/review/delete?reviewId=${r.reviewId}">Delete</a>
        </div>
      </div>`).join("");
  } catch (err) {
    showMessage("Failed to load your reviews. Please try again.", "error");
  }
}
