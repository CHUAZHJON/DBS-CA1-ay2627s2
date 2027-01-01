// Update Review page: /review/update?reviewId=6
// Calls PUT /api/review/update -> update_review procedure

let myReviews = [];   // used to pre-fill the form

document.addEventListener("DOMContentLoaded", async () => {
  if (!initPage()) return;

  const idInput = document.getElementById("reviewId");
  idInput.value = getQueryParam("reviewId") || "";

  // Load my reviews once, so the current rating and text can be shown
  try {
    const { ok, data } = await api("GET", "/api/review/retrieve/all");
    if (ok) myReviews = data.reviews;
  } catch (err) { /* form still works without pre-filling */ }

  fillForm(idInput.value);
  idInput.addEventListener("change", () => fillForm(idInput.value));
  document.getElementById("updateForm").addEventListener("submit", updateReview);
});

// Put the review's current values into the form (only for my own reviews;
// any other id is still sent, and update_review will refuse it)
function fillForm(reviewId) {
  const review = myReviews.find((r) => String(r.reviewId) === String(reviewId));
  const productLine = document.getElementById("productLine");
  if (review) {
    document.getElementById("rating").value = review.rating;
    document.getElementById("reviewText").value = review.reviewText;
    productLine.textContent = `Product: ${review.productName}`;
  } else {
    productLine.textContent = "Change the rating or text of one of your reviews";
  }
}

async function updateReview(e) {
  e.preventDefault();
  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  const body = {
    reviewId: document.getElementById("reviewId").value,
    rating: document.getElementById("rating").value,
    reviewText: document.getElementById("reviewText").value,
  };

  try {
    const { ok, data } = await api("PUT", "/api/review/update", body);
    if (ok) {
      setFlash(data.message);
      window.location.href = "/review/retrieve/all";
    } else {
      showMessage(data.message, "error");   // message from update_review
      button.disabled = false;
    }
  } catch (err) {
    showMessage("Cannot connect to the server. Please try again.", "error");
    button.disabled = false;
  }
}
