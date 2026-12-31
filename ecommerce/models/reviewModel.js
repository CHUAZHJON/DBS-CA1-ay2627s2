const { query } = require("../config/database");

// Each function only calls a stored procedure / function.
// All validation and access control happens inside the database
// (see database/02_create_review.sql and database/03_review_procedures.sql).

const createReview = async (memberId, productId, rating, reviewText) => {
  await query("CALL create_review($1, $2, $3, $4)", [memberId, productId, rating, reviewText]);
};

const getReviews = async (memberId) => {
  const result = await query("SELECT * FROM get_reviews($1)", [memberId]);
  return result.rows;
};

const updateReview = async (memberId, reviewId, rating, reviewText) => {
  await query("CALL update_review($1, $2, $3, $4)", [memberId, reviewId, rating, reviewText]);
};

const deleteReview = async (memberId, reviewId) => {
  await query("CALL delete_review($1, $2)", [memberId, reviewId]);
};

module.exports = { createReview, getReviews, updateReview, deleteReview };
