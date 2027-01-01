// Create Review page: /review/create
// Calls POST /api/review/create -> create_review procedure

document.addEventListener("DOMContentLoaded", () => {
  if (!initPage()) return;

  const productInput = document.getElementById("productId");

  // Coming from "Write a Review" on the products page: fill in the product
  const selectedId = localStorage.getItem("selectedProductId");
  if (selectedId) {
    productInput.value = selectedId;
    showProductName(selectedId);
  }

  // Typing a different product id updates the title
  productInput.addEventListener("change", () => showProductName(productInput.value));

  document.getElementById("reviewForm").addEventListener("submit", createReview);
});

// Look up the product so the title can say "Create Review for <name>"
async function showProductName(productId) {
  const title = document.getElementById("pageTitle");
  const hint = document.getElementById("productHint");
  title.textContent = "Create Review";
  hint.textContent = "";
  if (!productId) return;

  try {
    const { ok, data } = await api("GET", `/api/product/retrieve/${encodeURIComponent(productId)}`);
    if (ok) {
      title.textContent = `Create Review for ${data.product.name}`;
    } else {
      hint.textContent = "No product with this ID.";
    }
  } catch (err) {
    hint.textContent = "";
  }
}

async function createReview(e) {
  e.preventDefault();
  const button = e.target.querySelector("button[type='submit']");
  button.disabled = true;

  const body = {
    productId: document.getElementById("productId").value,
    rating: document.getElementById("rating").value,
    reviewText: document.getElementById("reviewText").value,
  };

  try {
    const { ok, data } = await api("POST", "/api/review/create", body);
    if (ok) {
      localStorage.removeItem("selectedProductId");
      localStorage.removeItem("selectedProductName");
      setFlash(data.message);
      window.location.href = "/review/retrieve/all";
    } else {
      // Message comes straight from the stored procedure, e.g.
      // "You can only review products from your completed orders."
      showMessage(data.message, "error");
      button.disabled = false;
    }
  } catch (err) {
    showMessage("Cannot connect to the server. Please try again.", "error");
    button.disabled = false;
  }
}
