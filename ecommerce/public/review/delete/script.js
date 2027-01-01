// Delete Review page: /review/delete?reviewId=6
// Calls DELETE /api/review/delete -> delete_review procedure
// (its comments are removed too, by ON DELETE CASCADE)

let myReviews = [];

document.addEventListener("DOMContentLoaded", async () => {
  if (!initPage()) return;

  const idInput = document.getElementById("reviewId");
  idInput.value = getQueryParam("reviewId") || "";

  try {
    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (ok) myReviews = data.reviews;
  } catch (err) { /* page still works without the preview */ }

  showPreview(idInput.value);
  idInput.addEventListener("change", () => showPreview(idInput.value));
  document.getElementById("deleteForm").addEventListener("submit", deleteReview);
});

// Show what is about to be deleted, so the member can check first
function showPreview(reviewId) {
  const preview = document.getElementById("reviewPreview");
  const review = myReviews.find((r) => String(r.reviewId) === String(reviewId));
  if (!review) {
    preview.innerHTML = "";
    return;
  }
  const comments = Number(review.commentCount);
  preview.innerHTML = `
    <div class="review-field"><span class="label">Product Name:</span> ${escapeHtml(review.productName)}</div>
    <div class="review-field"><span class="label">Rating:</span> <span class="stars">${stars(review.rating)}</span></div>
    <div class="review-field"><span class="label">Review Text:</span> ${escapeHtml(review.reviewText)}</div>
    <div class="warning-box">⚠️ This will permanently delete this review
      ${comments > 0 ? `and its <strong>${comments} comment${comments === 1 ? "" : "s"}</strong>` : ""}.</div>`;
}

async function deleteReview(e) {
  e.preventDefault();
  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  try {
    const { ok, data } = await api("DELETE", "/api/review/delete", {
      reviewId: document.getElementById("reviewId").value,
    });
    if (ok) {
      setFlash(data.message);
      window.location.href = "/review/retrieve/all";
    } else {
      showMessage(data.message, "error");   // message from delete_review
      button.disabled = false;
    }
  } catch (err) {
    showMessage("Cannot connect to the server. Please try again.", "error");
    button.disabled = false;
  }
}
