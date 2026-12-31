const reviewModel = require("../models/reviewModel");
const { handleDbError, emptyToNull } = require("../utils/dbErrors");

// The logged-in member's id always comes from the login token (req.user,
// set by verifyToken), never from the request body. A member therefore
// cannot act as someone else by changing an id in the form.

// POST /api/review/create   body: { productId, rating, reviewText }
const createReview = async (req, res) => {
  const { productId, rating, reviewText } = req.body;
  try {
    await reviewModel.createReview(
      req.user.id,
      emptyToNull(productId),
      emptyToNull(rating),
      emptyToNull(reviewText)
    );
    res.status(201).json({ success: true, message: "Review created successfully." });
  } catch (err) {
    handleDbError(err, res);
  }
};

// GET /api/review/retrieve/all
const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    handleDbError(err, res);
  }
};

// PUT /api/review/update   body: { reviewId, rating, reviewText }
const updateReview = async (req, res) => {
  const { reviewId, rating, reviewText } = req.body;
  try {
    await reviewModel.updateReview(
      req.user.id,
      emptyToNull(reviewId),
      emptyToNull(rating),
      emptyToNull(reviewText)
    );
    res.json({ success: true, message: "Review updated successfully." });
  } catch (err) {
    handleDbError(err, res);
  }
};

// DELETE /api/review/delete   body: { reviewId }
const deleteReview = async (req, res) => {
  const { reviewId } = req.body;
  try {
    await reviewModel.deleteReview(req.user.id, emptyToNull(reviewId));
    res.json({ success: true, message: "Review and its comments deleted successfully." });
  } catch (err) {
    handleDbError(err, res);
  }
};

module.exports = { createReview, getReviews, updateReview, deleteReview };
