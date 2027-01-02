const commentModel = require("../models/commentModel");
const { handleDbError, emptyToNull } = require("../utils/dbErrors");

// As with reviews, the logged-in member's id comes from the login token
// (req.user, set by verifyToken), never from the request body.

// POST /api/comment/create   body: { reviewId, parentCommentId, commentText }
// parentCommentId is empty/null for a top-level comment
const createComment = async (req, res) => {
  const { reviewId, parentCommentId, commentText } = req.body;
  try {
    await commentModel.createComment(
      req.user.id,
      emptyToNull(reviewId),
      emptyToNull(parentCommentId),
      emptyToNull(commentText)
    );
    res.status(201).json({ success: true, message: "Comment posted successfully." });
  } catch (err) {
    handleDbError(err, res);
  }
};

// GET /api/comment/retrieve/:reviewId
const getComments = async (req, res) => {
  try {
    const comments = await commentModel.getComments(emptyToNull(req.params.reviewId), req.user.id);
    res.json({ success: true, comments });
  } catch (err) {
    handleDbError(err, res);
  }
};

// DELETE /api/comment/delete   body: { commentId }
const deleteComment = async (req, res) => {
  const { commentId } = req.body;
  try {
    await commentModel.deleteComment(req.user.id, emptyToNull(commentId));
    res.json({ success: true, message: "Comment deleted successfully." });
  } catch (err) {
    handleDbError(err, res);
  }
};

module.exports = { createComment, getComments, deleteComment };
