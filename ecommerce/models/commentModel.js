const { query } = require("../config/database");

// Each function only calls a stored procedure / function.
// All validation and access control happens inside the database
// (see database/04_comment_procedures.sql).

const createComment = async (memberId, reviewId, parentCommentId, commentText) => {
  await query("CALL create_comment($1, $2, $3, $4)", [memberId, reviewId, parentCommentId, commentText]);
};

// Comments of one review in thread order, with depth and the
// can_reply / can_delete flags worked out for the logged-in member
const getComments = async (reviewId, memberId) => {
  const result = await query("SELECT * FROM get_comments($1, $2)", [reviewId, memberId]);
  return result.rows;
};

const deleteComment = async (memberId, commentId) => {
  await query("CALL delete_comment($1, $2)", [memberId, commentId]);
};

module.exports = { createComment, getComments, deleteComment };
