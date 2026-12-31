// Helpers shared by the controllers that call our stored procedures.

// Turn a database error into an HTTP response.
//  - P0001: raised by our own procedures with RAISE EXCEPTION
//           (e.g. "You can only update your own reviews.")
//           -> 400 Bad Request, show the procedure's message to the user
//  - 22P02: a value of the wrong type, e.g. "abc" typed as a rating
//  - 22003: a number too big for an INTEGER column
//  - anything else is unexpected -> log it, 500 Server Error
const handleDbError = (err, res) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  if (err.code === "22P02" || err.code === "22003") {
    return res.status(400).json({ success: false, message: "Please enter a valid number." });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

// An empty form field arrives as "" (or is missing). Send NULL instead,
// so the stored procedure's own check produces the error message.
const emptyToNull = (value) =>
  value === undefined || value === null || value === "" ? null : value;

module.exports = { handleDbError, emptyToNull };
