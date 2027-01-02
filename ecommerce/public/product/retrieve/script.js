// Product page: /product/retrieve
//  - without ?productId=  -> list of all products (starter code)
//  - with ?productId=1    -> single product, its reviews, and the nested
//                            comments on each review (comments feature)
// Helpers such as api(), escapeHtml(), stars() and formatDate() come from
// /review/common.js, which is loaded first.

let allProducts = [];
let currentReviews = [];        // reviews shown on the single product page
const commentReview = {};       // commentId -> reviewId (to refresh the right review)

document.addEventListener("DOMContentLoaded", () => {
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;

  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const productId = getQueryParam("productId");
  if (productId) {
    loadProductDetail(productId);
  } else {
    loadProducts();
  }
});

// =============================================================
// Create a comment (top-level when parentCommentId is null, or a reply)
// Note: the buttons call window.createComment(...). Inside an onclick
// attribute the browser looks names up on `document` first, and
// document.createComment() is a built-in DOM method, so a plain
// createComment(...) would call the browser's function instead of ours.
// 1. Read the review ID and comment text from the form
// 2. Send a POST request to /api/comment/create
// 3. Display a success or error message
// All rules are checked by the create_comment procedure; its message
// is shown under the review.
// =============================================================
async function createComment(reviewId, parentCommentId = null) {
  const textBox = parentCommentId
    ? document.getElementById(`reply-text-${parentCommentId}`)
    : document.getElementById(`comment-text-${reviewId}`);

  try {
    const { ok, data } = await api("POST", "/api/comment/create", {
      reviewId,
      parentCommentId,
      commentText: textBox.value,
    });
    if (ok) {
      textBox.value = "";
      showReviewMessage(reviewId, data.message, "success");
      await loadComments(reviewId);
    } else {
      showReviewMessage(reviewId, data.message, "error");
    }
  } catch (err) {
    showReviewMessage(reviewId, "Cannot connect to the server. Please try again.", "error");
  }
}

// =============================================================
// Delete one of my comments
// 1. Read the comment ID
// 2. Send a DELETE request to /api/comment/delete
// 3. Display a success or error message
// (A comment that has replies is kept as "[This comment has been
//  deleted]" by delete_comment, so the replies are not lost.)
// =============================================================
async function deleteComment(commentId) {
  const reviewId = commentReview[commentId];
  if (!confirm("Delete this comment?")) return;

  try {
    const { ok, data } = await api("DELETE", "/api/comment/delete", { commentId });
    if (ok) {
      showReviewMessage(reviewId, data.message, "success");
      await loadComments(reviewId);
    } else {
      showReviewMessage(reviewId, data.message, "error");
    }
  } catch (err) {
    showReviewMessage(reviewId, "Cannot connect to the server. Please try again.", "error");
  }
}

// ---------------- Single product page ----------------

async function loadProductDetail(productId) {
  document.getElementById("listView").classList.add("hidden");
  const detail = document.getElementById("detailView");
  detail.classList.remove("hidden");
  document.getElementById("pageTitle").textContent = "Retrieve Single Product";
  document.getElementById("pageSubtitle").textContent = "Product details, reviews and comments";

  try {
    const { ok, data } = await api("GET", `/api/product/retrieve/${encodeURIComponent(productId)}`);
    if (!ok) {
      showError(data.message || "Product not found.");
      detail.innerHTML = `<p><a class="back-link" href="/product/retrieve">← Back to all products</a></p>`;
      return;
    }

    const p = data.product;
    currentReviews = data.reviews;

    detail.innerHTML = `
      <p><a class="back-link" href="/product/retrieve">← Back to all products</a></p>

      <div class="detail-card">
        <div class="table-scroll">
          <table class="detail-table">
            <thead>
              <tr>
                <th>Name</th><th>Description</th><th>Unit Price</th><th>Country</th>
                <th>Product Type</th><th>Image</th><th>Manufactured On</th>
              </tr>
            </thead>
            <tbody>
              <tr>
                <td><strong>${escapeHtml(p.name)}</strong></td>
                <td>${escapeHtml(p.description || "-")}</td>
                <td>S$${parseFloat(p.unitPrice).toFixed(2)}</td>
                <td>${escapeHtml(p.country || "-")}</td>
                <td>${escapeHtml(p.productType || "-")}</td>
                <td><div class="detail-image">🍶</div></td>
                <td>${p.manufacturedOn ? new Date(p.manufacturedOn).toLocaleDateString() : "-"}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <button class="btn-review detail-review-btn"
                onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">✍️ Write a Review</button>
      </div>

      <h2 class="section-title">Reviews For This Product (${currentReviews.length})</h2>
      <div id="reviewList">
        ${currentReviews.length === 0
          ? `<div class="detail-card empty-note">No reviews yet for this product.</div>`
          : currentReviews.map(renderReviewBlock).join("")}
      </div>`;

    // Load the comment thread of every review at the same time
    await Promise.all(currentReviews.map((r) => loadComments(r.id)));
  } catch (err) {
    showError("Failed to load the product. Please try again.");
  }
}

function renderReviewBlock(r) {
  const isMyReview = Number(localStorage.getItem("memberId")) === r.memberId;

  // The review author may not post a top-level comment on their own review
  // (create_comment enforces this too); they can only reply to others.
  const commentForm = isMyReview
    ? `<p class="hint">This is your review. You can reply to other members' comments above.</p>`
    : `<div class="comment-form">
         <textarea id="comment-text-${r.id}" placeholder="Write a comment..."></textarea>
         <button class="btn-small btn-primary-small" onclick="window.createComment(${r.id})">Post Comment</button>
       </div>`;

  return `
    <div class="detail-card review-block" id="review-${r.id}">
      <div class="review-line"><span class="label">Member Username:</span> ${escapeHtml(r.memberUsername)}
        ${isMyReview ? `<span class="badge">You</span>` : ""}</div>
      <div class="review-line"><span class="label">Rating:</span> <span class="stars">${stars(r.rating)}</span></div>
      <div class="review-line"><span class="label">Review Text:</span> ${escapeHtml(r.reviewText)}</div>
      <div class="review-line"><span class="label">Last Updated:</span> ${formatDate(r.updatedAt)}</div>

      <div class="comments-box">
        <div class="comments-title">💬 Comments (<span id="comment-count-${r.id}">0</span>)</div>
        <div id="message-${r.id}" class="message hidden"></div>
        <div id="comments-${r.id}" class="comment-thread"><p class="hint">Loading comments...</p></div>
        ${commentForm}
      </div>
    </div>`;
}

// Fetch the comments of one review (already in thread order, with depth)
async function loadComments(reviewId) {
  const box = document.getElementById(`comments-${reviewId}`);
  const { ok, data } = await api("GET", `/api/comment/retrieve/${reviewId}`);
  if (!ok) {
    box.innerHTML = `<p class="hint">${escapeHtml(data.message || "Could not load comments.")}</p>`;
    return;
  }

  const comments = data.comments;
  document.getElementById(`comment-count-${reviewId}`).textContent =
    comments.filter((c) => !c.isDeleted).length;

  if (comments.length === 0) {
    box.innerHTML = `<p class="hint">No comments yet.</p>`;
    return;
  }

  const review = currentReviews.find((r) => r.id === reviewId);
  box.innerHTML = comments.map((c) => {
    commentReview[c.commentId] = reviewId;
    const indent = Math.min(c.depth, 8) * 28;   // deeper replies are indented more

    if (c.isDeleted) {
      return `
        <div class="comment comment-deleted" style="margin-left:${indent}px">
          <div class="comment-text">${escapeHtml(c.commentText)}</div>
        </div>`;
    }

    const isAuthor = review && c.memberId === review.memberId;
    return `
      <div class="comment" style="margin-left:${indent}px">
        <div class="comment-head">
          <strong>${escapeHtml(c.memberUsername)}</strong>
          ${isAuthor ? `<span class="badge">Review author</span>` : ""}
          <span class="comment-date">${formatDate(c.createdAt)}</span>
        </div>
        <div class="comment-text">${escapeHtml(c.commentText)}</div>
        <div class="comment-actions">
          ${c.canReply ? `<button class="btn-link" onclick="toggleReply(${c.commentId})">Reply</button>` : ""}
          ${c.canDelete ? `<button class="btn-link btn-link-danger" onclick="deleteComment(${c.commentId})">Delete</button>` : ""}
        </div>
        <div class="comment-form hidden" id="reply-form-${c.commentId}">
          <textarea id="reply-text-${c.commentId}" placeholder="Reply to ${escapeHtml(c.memberUsername)}..."></textarea>
          <button class="btn-small btn-primary-small" onclick="window.createComment(${reviewId}, ${c.commentId})">Post Reply</button>
          <button class="btn-small" onclick="toggleReply(${c.commentId})">Cancel</button>
        </div>
      </div>`;
  }).join("");
}

function toggleReply(commentId) {
  document.getElementById(`reply-form-${commentId}`).classList.toggle("hidden");
}

function showReviewMessage(reviewId, text, type) {
  const el = document.getElementById(`message-${reviewId}`);
  if (!el) return;
  el.textContent = text;
  el.className = `message ${type}`;
}

// ---------------- Product list (starter code) ----------------

async function loadProducts() {
  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/product/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();
    if (data.success) {
      allProducts = data.products;
      renderProducts(allProducts);
    } else {
      showError(data.message);
    }
  } catch (err) {
    showError("Failed to load products. Please try again.");
  }
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");

  countEl.textContent = `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;

  if (products.length === 0) {
    grid.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">🔍</div>
        <h3>No products found</h3>
        <p>Try adjusting your search or filter.</p>
      </div>`;
    return;
  }

  grid.innerHTML = products.map((p) => {
    const stockClass = p.stockQuantity === 0 ? "out" : p.stockQuantity < 20 ? "low" : "";
    const stockLabel = p.stockQuantity === 0 ? "Out of Stock" : `${p.stockQuantity} in stock`;
    return `
      <div class="product-card">
        <div class="product-image-wrapper">
          <div class="product-image-placeholder">🍶</div>
          <span class="product-type-badge">${p.productType || "Bottle"}</span>
        </div>
        <div class="product-body">
          <div class="product-name">${p.name}</div>
          <div class="product-description">${p.description || "No description available."}</div>
          <div class="product-country">🌏 Made in ${p.country || "N/A"}</div>
          <div class="product-meta">
            <span class="product-price">S$${parseFloat(p.unitPrice).toFixed(2)}</span>
            <span class="product-stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn-view" onclick="window.location.href='/product/retrieve?productId=${p.id}'">
            💬 View Reviews
          </button>
          <button class="btn-review" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
            ✍️ Write a Review
          </button>
        </div>
      </div>`;
  }).join("");
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  let filtered = allProducts.filter((p) => {
    const matchSearch =
      p.name.toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    const matchCategory = !category || p.productType === category;
    return matchSearch && matchCategory;
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc") filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc") filtered.sort((a, b) => a.name.localeCompare(b.name));

  renderProducts(filtered);
}

function goToReview(productId, productName) {
  localStorage.setItem("selectedProductId", productId);
  localStorage.setItem("selectedProductName", decodeURIComponent(productName));
  window.location.href = "/review/create";
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
