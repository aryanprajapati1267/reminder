/**
 * Google Apps Script - Multi-User Smart Reminder Backend
 * Web App URL: https://script.google.com/macros/s/AKfycbw9bmLhksTAH7iO1ptSSgOWKpzcqZkMq0ndWRvE5PSIpsQYzaYdXMqqGIVsaeTI8gKv-Q/exec
 * 
 * Google Sheets Structure:
 * - Users sheet:
 *   A = id
 *   B = name
 *   C = email
 *   D = password
 *   E = createdAt
 * 
 * - Reminders sheet:
 *   A = ReminderID
 *   B = UserID
 *   C = Title
 *   D = Description
 *   E = Date
 *   F = Time
 *   G = Category
 *   H = Priority
 *   I = Repeat
 *   J = Status
 *   K = CreatedAt
 *   L = UpdatedAt
 * 
 * - OTP sheet:
 *   A = id
 *   B = email
 *   C = otp
 *   D = purpose
 *   E = expiresAt
 *   F = verified
 *   G = createdAt
 */

// Configuration
var SPREADSHEET_ID = ""; // Leave blank if this script is container-bound to the spreadsheet
var USERS_SHEET = "Users";
var REMINDERS_SHEET = "Reminders";
var OTP_SHEET = "OTP";
var SESSIONS_SHEET = "Sessions";
var NOTIFICATION_LOG_SHEET = "NotificationLog";
var DEFAULT_TIMEZONE = "Asia/Kolkata";
var DEFAULT_ONESIGNAL_APP_ID = "8eaf2597-8ab0-4cc4-9a2b-ac8040d1a021";
var OTP_EXPIRATION_MINUTES = 5;
var SESSION_EXPIRATION_DAYS = 30;
var EMAIL_SENDER_NAME = "Smart Reminder";
var EMAIL_TAGLINE = "Never miss what matters";
var EMAIL_REPLY_TO = ""; // Optional support reply-to address
var SEND_WELCOME_EMAIL = true;
var SEND_LOGIN_NOTIFICATION_EMAIL = true;

/**
 * Run this function once from the Apps Script editor to authorize email permissions:
 * Select 'authorizeMailApp' in the function dropdown and click 'Run'.
 */
function authorizeMailApp() {
  var remaining = MailApp.getRemainingDailyQuota();
  return "MailApp authorization successful (remaining daily quota: " + remaining + ")";
}

/**
 * Helper to get the target Google Spreadsheet
 */
function getSpreadsheet() {
  if (SPREADSHEET_ID && SPREADSHEET_ID.trim() !== "") {
    return SpreadsheetApp.openById(SPREADSHEET_ID.trim());
  }
  return SpreadsheetApp.getActiveSpreadsheet();
}

/**
 * Helper to get the Users / User_Profiles sheet.
 * Checks for "User_Profiles" first (per schema requirement), then "Users", case-insensitively.
 */
function getUserSheet(ss) {
  if (!ss) ss = getSpreadsheet();
  var sheet = ss.getSheetByName("User_Profiles") ||
              ss.getSheetByName("user_profiles") ||
              ss.getSheetByName(USERS_SHEET) ||
              ss.getSheetByName("Users") ||
              ss.getSheetByName("users");
  if (!sheet) {
    var allSheets = ss.getSheets();
    for (var i = 0; i < allSheets.length; i++) {
      var sName = allSheets[i].getName().trim().toLowerCase().replace(/[\s_-]/g, "");
      if (sName === "userprofiles" || sName === "users" || sName === "userprofile") {
        return allSheets[i];
      }
    }
  }
  return sheet;
}

/**
 * Dynamically resolves column indices (1-indexed for SpreadsheetApp getRange)
 * based on header row (Row 1). Defaults to 1=id, 2=name, 3=email, 4=password, 5=createdAt.
 */
function getUserColumnIndices(sheet) {
  var cols = {
    id: 1,
    name: 2,
    email: 3,
    password: 4,
    createdAt: 5
  };

  if (!sheet || sheet.getLastRow() < 1) {
    return cols;
  }

  var numCols = Math.max(sheet.getLastColumn(), 5);
  var headerValues = sheet.getRange(1, 1, 1, numCols).getValues()[0];

  for (var c = 0; c < headerValues.length; c++) {
    var h = (headerValues[c] || "").toString().trim().toLowerCase().replace(/[\s_-]/g, "");
    if (!h) continue;

    if (h === "id" || h === "userid") {
      cols.id = c + 1;
    } else if (h === "name" || h === "fullname" || h === "username") {
      cols.name = c + 1;
    } else if (h === "email" || h === "emailaddress" || h === "useremail") {
      cols.email = c + 1;
    } else if (h === "password" || h === "pass" || h === "passwordhash") {
      cols.password = c + 1;
    } else if (h === "createdat" || h === "created" || h === "creationdate" || h === "datecreated") {
      cols.createdAt = c + 1;
    }
  }

  return cols;
}

/**
 * Verifies entered password against stored password value.
 * Supports:
 * - Plain-text passwords (exact and trimmed accidental whitespace)
 * - Salted SHA-256 hashes formatted as "salt:hash" or "sha256:salt:hash"
 */
function verifyPassword(enteredPassword, storedPassword) {
  if (storedPassword === null || storedPassword === undefined) return false;
  var stored = storedPassword.toString();
  var entered = (enteredPassword || "").toString();

  // 1. Direct plain-text match (exact)
  if (stored === entered) {
    return true;
  }
  // 2. Direct plain-text match (trimmed accidental whitespace)
  if (stored.trim() === entered.trim()) {
    return true;
  }

  // 3. Salted hash format check: salt:hash or sha256:salt:hash
  var parts = stored.split(":");
  if (parts.length === 2) {
    var salt = parts[0];
    var expectedHash = parts[1];
    var computedExact = computeHashWithSalt(entered, salt);
    var computedTrimmed = computeHashWithSalt(entered.trim(), salt);
    if (computedExact.toLowerCase() === expectedHash.toLowerCase() ||
        computedTrimmed.toLowerCase() === expectedHash.toLowerCase()) {
      return true;
    }
  } else if (parts.length === 3 && parts[0].toLowerCase() === "sha256") {
    var salt = parts[1];
    var expectedHash = parts[2];
    var computedExact = computeHashWithSalt(entered, salt);
    var computedTrimmed = computeHashWithSalt(entered.trim(), salt);
    if (computedExact.toLowerCase() === expectedHash.toLowerCase() ||
        computedTrimmed.toLowerCase() === expectedHash.toLowerCase()) {
      return true;
    }
  }

  return false;
}

function computeHashWithSalt(password, salt) {
  var raw = salt + password;
  var digest = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, raw, Utilities.Charset.UTF_8);
  return bytesToHex(digest);
}

function bytesToHex(bytes) {
  var hex = "";
  for (var i = 0; i < bytes.length; i++) {
    var byteVal = bytes[i];
    if (byteVal < 0) byteVal += 256;
    var byteHex = byteVal.toString(16);
    if (byteHex.length === 1) byteHex = "0" + byteHex;
    hex += byteHex;
  }
  return hex;
}

function sha256Hex(input) {
  var digest = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, (input || "").toString(), Utilities.Charset.UTF_8);
  return bytesToHex(digest);
}

function generateOpaqueToken() {
  var part1 = sha256Hex(Utilities.getUuid() + ":" + new Date().getTime() + ":" + Math.random());
  var part2 = sha256Hex(Utilities.getUuid() + ":" + Math.random() + ":" + new Date().getTime());
  return part1 + part2;
}

function hashPassword(password) {
  var salt = sha256Hex(Utilities.getUuid() + ":" + new Date().getTime() + ":" + Math.random()).substring(0, 16);
  var hash = computeHashWithSalt((password || "").toString(), salt);
  return salt + ":" + hash;
}

function getSessionsSheet(ss) {
  if (!ss) ss = getSpreadsheet();
  var sheet = ss.getSheetByName(SESSIONS_SHEET);
  if (!sheet) {
    sheet = ss.insertSheet(SESSIONS_SHEET);
    sheet.appendRow(["tokenHash", "userId", "email", "expiresAt", "createdAt", "revoked"]);
  }
  return sheet;
}

function issueSessionToken(ss, userId, email) {
  if (!ss) ss = getSpreadsheet();
  var sheet = getSessionsSheet(ss);
  var rawToken = generateOpaqueToken();
  var tokenHash = sha256Hex(rawToken);
  var now = new Date();
  var expiresAt = new Date(now.getTime() + SESSION_EXPIRATION_DAYS * 24 * 60 * 60 * 1000).toISOString();
  sheet.appendRow([
    tokenHash,
    userId.toString().trim(),
    (email || "").toString().trim().toLowerCase(),
    expiresAt,
    now.toISOString(),
    "FALSE"
  ]);
  return rawToken;
}

function requireValidSession(ss, payloadOrParams) {
  var token = (payloadOrParams && (payloadOrParams.token || payloadOrParams.sessionToken) || "").toString().trim();
  if (!token) {
    return {
      ok: false,
      unauthorized: true,
      message: "Unauthorized: valid session token required"
    };
  }

  var tokenHash = sha256Hex(token);
  var sessionsSheet = ss.getSheetByName(SESSIONS_SHEET);
  if (!sessionsSheet || sessionsSheet.getLastRow() <= 1) {
    return {
      ok: false,
      unauthorized: true,
      message: "Session expired or invalid. Please login again."
    };
  }

  var rows = sessionsSheet.getRange(2, 1, sessionsSheet.getLastRow() - 1, 6).getValues();
  var nowTime = new Date().getTime();
  for (var i = rows.length - 1; i >= 0; i--) {
    var rowHash = (rows[i][0] || "").toString().trim();
    if (rowHash === tokenHash) {
      var sessionUserId = (rows[i][1] || "").toString().trim();
      var sessionEmail = (rows[i][2] || "").toString().trim().toLowerCase();
      var expiresAtMs = new Date(rows[i][3]).getTime();
      var revoked = (rows[i][5] || "").toString().trim().toUpperCase() === "TRUE";

      if (revoked || isNaN(expiresAtMs) || nowTime > expiresAtMs || !sessionUserId) {
        return {
          ok: false,
          unauthorized: true,
          message: "Session expired or invalid. Please login again."
        };
      }

      var explicitUserId = (payloadOrParams.userId || payloadOrParams.UserID || "").toString().trim();
      if (explicitUserId && explicitUserId !== sessionUserId) {
        return {
          ok: false,
          unauthorized: true,
          message: "Unauthorized: userId does not match active session"
        };
      }

      return {
        ok: true,
        tokenHash: tokenHash,
        userId: sessionUserId,
        email: sessionEmail
      };
    }
  }

  return {
    ok: false,
    unauthorized: true,
    message: "Session expired or invalid. Please login again."
  };
}

function revokeSessionToken(ss, token) {
  if (!token) return false;
  var tokenHash = sha256Hex(token.toString().trim());
  var sheet = ss.getSheetByName(SESSIONS_SHEET);
  if (!sheet || sheet.getLastRow() <= 1) return false;
  var rows = sheet.getRange(2, 1, sheet.getLastRow() - 1, 6).getValues();
  var revokedAny = false;
  for (var i = 0; i < rows.length; i++) {
    if ((rows[i][0] || "").toString().trim() === tokenHash) {
      sheet.getRange(i + 2, 6).setValue("TRUE");
      revokedAny = true;
    }
  }
  return revokedAny;
}

function revokeUserSessions(ss, userId, exceptTokenHash) {
  if (!userId) return;
  var sheet = ss.getSheetByName(SESSIONS_SHEET);
  if (!sheet || sheet.getLastRow() <= 1) return;
  var rows = sheet.getRange(2, 1, sheet.getLastRow() - 1, 6).getValues();
  for (var i = 0; i < rows.length; i++) {
    var rowHash = (rows[i][0] || "").toString().trim();
    var rowUid = (rows[i][1] || "").toString().trim();
    if (rowUid === userId && (!exceptTokenHash || rowHash !== exceptTokenHash)) {
      sheet.getRange(i + 2, 6).setValue("TRUE");
    }
  }
}

/**
 * Standard JSON response builder with CORS support
 */
function jsonResponse(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

/**
 * Handles HTTP GET requests
 * Supported actions:
 * - getReminders (?action=getReminders&userId=...)
 * - getUser (?action=getUser&userId=... or &email=...)
 */
function doGet(e) {
  try {
    var params = (e && e.parameter) ? e.parameter : {};
    var action = params.action || "";

    switch (action) {
      case "getReminders":
        return handleGetReminders(params);

      case "getUser":
        return handleGetUser(params);

      default:
        return jsonResponse({
          success: false,
          message: "Invalid GET action"
        });
    }
  } catch (error) {
    return jsonResponse({
      success: false,
      message: "Server GET error: " + error.toString()
    });
  }
}

/**
 * Handles HTTP POST requests
 * Supported actions:
 * - signup
 * - login
 * - getUser
 * - getReminders (fallback support)
 * - updateProfile
 * - changePassword
 * - resetPassword
 * - addReminder
 * - updateReminder
 * - deleteReminder
 * - sendSignupOtp
 * - sendLoginOtp
 * - sendResetOtp
 * - verifyOtp
 */
function doPost(e) {
  try {
    if (!e || (!e.postData && !e.parameter)) {
      return jsonResponse({
        success: false,
        message: "POST body is missing"
      });
    }

    var data = {};
    if (e.postData && e.postData.contents) {
      try {
        data = JSON.parse(e.postData.contents);
      } catch (parseErr) {
        // Fallback if form URL-encoded or raw parameter
        data = e.parameter || {};
      }
    } else if (e.parameter) {
      data = e.parameter;
    }

    if (!data || Object.keys(data).length === 0) {
      return jsonResponse({
        success: false,
        message: "POST body is missing"
      });
    }

    var action = data.action || (e.parameter && e.parameter.action) || "";

    switch (action) {
      case "signup":
        return handleSignup(data);

      case "login":
        return handleLogin(data);

      case "logout":
        return handleLogout(data);

      case "getUser":
        return handleGetUser(data);

      case "getReminders":
        return handleGetReminders(data);

      case "updateProfile":
        return handleUpdateProfile(data);

      case "changePassword":
        return handleChangePassword(data);

      case "resetPassword":
        return handleResetPassword(data);

      case "addReminder":
        return handleAddReminder(data);

      case "updateReminder":
        return handleUpdateReminder(data);

      case "deleteReminder":
        return handleDeleteReminder(data);

      case "sendSignupOtp":
        return handleSendSignupOtp(data);

      case "sendLoginOtp":
        return handleSendLoginOtp(data);

      case "sendResetOtp":
        return handleSendResetOtp(data);

      case "verifyOtp":
        return handleVerifyOtp(data);

      default:
        return jsonResponse({
          success: false,
          message: "Invalid POST action"
        });
    }
  } catch (error) {
    return jsonResponse({
      success: false,
      message: "Server POST error: " + error.toString()
    });
  }
}

// =============================================================================
// USER AUTHENTICATION & MANAGEMENT HANDLERS
// =============================================================================

/**
 * SIGNUP
 * Generates a unique UserID and saves: id, name, email, password, createdAt
 * Validates OTP verification if OTP was sent for this email.
 */
function handleSignup(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var name = (data.name || "").toString().trim();
    var email = (data.email || "").toString().trim();
    var password = (data.password || "").toString();

    if (!name || !email || !password) {
      return jsonResponse({
        success: false,
        message: "Name, email, and password are required"
      });
    }

    var cleanEmail = email.toLowerCase();
    var ss = getSpreadsheet();
    var sheet = getUserSheet(ss);
    if (!sheet) {
      sheet = ss.insertSheet(USERS_SHEET);
      sheet.appendRow(["id", "name", "email", "password", "createdAt"]);
    }

    var cols = getUserColumnIndices(sheet);
    var lastRow = sheet.getLastRow();
    if (lastRow > 1) {
      var emailValues = sheet.getRange(2, cols.email, lastRow - 1, 1).getValues();
      for (var i = 0; i < emailValues.length; i++) {
        if (emailValues[i][0].toString().trim().toLowerCase() === cleanEmail) {
          return jsonResponse({
            success: false,
            message: "Email is already registered"
          });
        }
      }
    }

    // Require a verified, unexpired signup OTP record
    var otpSheet = ss.getSheetByName(OTP_SHEET);
    var isOtpVerified = false;
    var verifiedOtpRowIndex = -1;
    var nowTime = new Date().getTime();

    if (otpSheet && otpSheet.getLastRow() > 1) {
      var otpCols = Math.max(otpSheet.getLastColumn(), 7);
      var otpData = otpSheet.getRange(2, 1, otpSheet.getLastRow() - 1, otpCols).getValues();
      for (var k = otpData.length - 1; k >= 0; k--) {
        var oEmail = (otpData[k][1] || "").toString().trim().toLowerCase();
        var oPurpose = (otpData[k][3] || "").toString().trim().toLowerCase();
        var oExpiresAt = new Date(otpData[k][4]).getTime();
        var oVerified = (otpData[k][5] || "").toString().trim().toUpperCase();

        if (oEmail === cleanEmail && oPurpose === "signup") {
          var maxValidTime = oExpiresAt + (10 * 60 * 1000);
          if (oVerified === "TRUE" && !isNaN(oExpiresAt) && nowTime <= maxValidTime) {
            isOtpVerified = true;
            verifiedOtpRowIndex = k + 2;
          }
          break;
        }
      }
    }

    if (!isOtpVerified) {
      return jsonResponse({
        success: false,
        message: "Email verification required. Please verify OTP first."
      });
    }

    // Consume the verified OTP record so it cannot be reused
    if (verifiedOtpRowIndex > 0 && otpSheet) {
      otpSheet.getRange(verifiedOtpRowIndex, 6).setValue("CONSUMED");
    }

    // Generate unique UserID: USR-TIMESTAMP
    var userId = "USR-" + new Date().getTime();
    var createdAt = new Date().toISOString();
    var hashedPassword = hashPassword(password);

    var numCols = Math.max(cols.id, cols.name, cols.email, cols.password, cols.createdAt, sheet.getLastColumn());
    var newRow = [];
    for (var c = 0; c < numCols; c++) {
      newRow.push("");
    }
    newRow[cols.id - 1] = userId;
    newRow[cols.name - 1] = name;
    newRow[cols.email - 1] = email;
    newRow[cols.password - 1] = hashedPassword;
    newRow[cols.createdAt - 1] = createdAt;
    sheet.appendRow(newRow);

    if (SEND_WELCOME_EMAIL) {
      try {
        sendAccountCreatedEmail(email, name, userId);
      } catch (mailErr) {
        Logger.log("[EMAIL] Welcome email skipped for " + email + ": " + mailErr.toString());
      }
    }

    return jsonResponse({
      success: true,
      message: "User registered successfully",
      user: {
        id: userId,
        name: name,
        email: email
      }
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Signup error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * LOGIN
 * Validates credentials and returns user details.
 * Returns: { success: true, message: "Login successful", otpRequired: true, user: { id, name, email } }
 */
function handleLogin(data) {
  var email = (data.email || "").toString().trim().toLowerCase();
  var password = (data.password || "").toString();

  if (!email || !password) {
    return jsonResponse({
      success: false,
      message: "Email and password are required"
    });
  }

  var ss = getSpreadsheet();
  var sheet = getUserSheet(ss);
  if (!sheet) {
    return jsonResponse({
      success: false,
      message: "Users sheet not found"
    });
  }

  var lastRow = sheet.getLastRow();
  if (lastRow <= 1) {
    return jsonResponse({
      success: false,
      message: "Invalid email or password"
    });
  }

  var cols = getUserColumnIndices(sheet);
  var maxCol = Math.max(cols.id, cols.name, cols.email, cols.password, cols.createdAt, sheet.getLastColumn());
  var values = sheet.getRange(2, 1, lastRow - 1, maxCol).getValues();
  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    var rowEmail = (row[cols.email - 1] || "").toString().trim().toLowerCase();
    var rowPassword = (row[cols.password - 1] || "").toString();

    if (rowEmail === email && verifyPassword(password, rowPassword)) {
      var uid = (row[cols.id - 1] || "").toString().trim();
      var uName = (row[cols.name - 1] || "").toString().trim();
      var uRawEmail = (row[cols.email - 1] || "").toString().trim();
      var sessionToken = issueSessionToken(ss, uid, rowEmail);

      if (SEND_LOGIN_NOTIFICATION_EMAIL) {
        try {
          sendLoginAlertEmail(uRawEmail || rowEmail, uName, new Date());
        } catch (mailErr) {
          Logger.log("[EMAIL] Login alert email skipped for " + rowEmail + ": " + mailErr.toString());
        }
      }

      return jsonResponse({
        success: true,
        message: "Login successful",
        otpRequired: true,
        token: sessionToken,
        user: {
          id: uid,
          name: uName,
          email: uRawEmail
        }
      });
    }
  }

  return jsonResponse({
    success: false,
    message: "Invalid email or password"
  });
}

/**
 * LOGOUT
 * Revokes the current session token server-side.
 */
function handleLogout(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);
    var ss = getSpreadsheet();
    var token = (data.token || data.sessionToken || "").toString().trim();
    revokeSessionToken(ss, token);
    return jsonResponse({
      success: true,
      message: "Logged out successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Logout error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * GET USER
 * Requires valid session token and strictly returns the authenticated user's profile.
 */
function handleGetUser(params) {
  var ss = getSpreadsheet();
  var session = requireValidSession(ss, params);
  if (!session.ok) {
    return jsonResponse({
      success: false,
      unauthorized: true,
      message: session.message
    });
  }

  var userId = session.userId;
  var reqId = (params.id || "").toString().trim();
  if (reqId && reqId !== userId) {
    return jsonResponse({
      success: false,
      unauthorized: true,
      message: "Unauthorized: cannot inspect another user"
    });
  }

  var sheet = getUserSheet(ss);
  if (!sheet) {
    return jsonResponse({
      success: false,
      message: "Users sheet not found"
    });
  }

  var lastRow = sheet.getLastRow();
  if (lastRow <= 1) {
    return jsonResponse({
      success: false,
      message: "User not found"
    });
  }

  var cols = getUserColumnIndices(sheet);
  var maxCol = Math.max(cols.id, cols.name, cols.email, cols.createdAt, sheet.getLastColumn());
  var values = sheet.getRange(2, 1, lastRow - 1, maxCol).getValues();
  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    var rowId = (row[cols.id - 1] || "").toString().trim();
    if (rowId === userId) {
      return jsonResponse({
        success: true,
        user: {
          id: rowId,
          name: (row[cols.name - 1] || "").toString(),
          email: (row[cols.email - 1] || "").toString(),
          createdAt: formatCellString(row[cols.createdAt - 1])
        }
      });
    }
  }

  return jsonResponse({
    success: false,
    message: "User not found"
  });
}

/**
 * UPDATE PROFILE
 * Requires valid session token and updates strictly the authenticated user's row.
 * Verifies that any new email is not already taken by another UserID.
 */
function handleUpdateProfile(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var ss = getSpreadsheet();
    var session = requireValidSession(ss, data);
    if (!session.ok) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: session.message
      });
    }

    var userId = session.userId;
    var reqId = (data.id || "").toString().trim();
    if (reqId && reqId !== userId) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: "Unauthorized: cannot update another user's profile"
      });
    }

    var newName = (data.name !== undefined) ? data.name.toString().trim() : null;
    var newEmail = (data.email !== undefined) ? data.email.toString().trim() : null;

    var sheet = getUserSheet(ss);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "Users sheet not found"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var cols = getUserColumnIndices(sheet);
    var maxCol = Math.max(cols.id, cols.name, cols.email, cols.createdAt, sheet.getLastColumn());
    var values = sheet.getRange(2, 1, lastRow - 1, maxCol).getValues();
    var userRowIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var rowId = (values[i][cols.id - 1] || "").toString().trim();
      if (rowId === userId) {
        userRowIndex = i;
        break;
      }
    }

    if (userRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    // If changing email, check that no OTHER user is already using it
    if (newEmail) {
      var cleanNewEmail = newEmail.toLowerCase();
      for (var j = 0; j < values.length; j++) {
        if (j !== userRowIndex) {
          var otherEmail = (values[j][cols.email - 1] || "").toString().trim().toLowerCase();
          if (otherEmail === cleanNewEmail) {
            return jsonResponse({
              success: false,
              message: "Email is already in use by another user"
            });
          }
        }
      }
    }

    var targetSheetRow = userRowIndex + 2;
    var finalName = (newName !== null) ? newName : (values[userRowIndex][cols.name - 1] || "").toString();
    var finalEmail = (newEmail !== null) ? newEmail : (values[userRowIndex][cols.email - 1] || "").toString();

    if (newName !== null) {
      sheet.getRange(targetSheetRow, cols.name).setValue(finalName);
    }
    if (newEmail !== null) {
      sheet.getRange(targetSheetRow, cols.email).setValue(finalEmail);
    }

    return jsonResponse({
      success: true,
      message: "Profile updated successfully",
      user: {
        id: userId,
        name: finalName,
        email: finalEmail
      }
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Update profile error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * CHANGE PASSWORD
 * Requires valid session token, currentPassword, and newPassword.
 * Verifies currentPassword before hashing and saving newPassword.
 */
function handleChangePassword(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var ss = getSpreadsheet();
    var session = requireValidSession(ss, data);
    if (!session.ok) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: session.message
      });
    }

    var userId = session.userId;
    var email = (data.email || "").toString().trim().toLowerCase();
    var currentPassword = (data.currentPassword || "").toString();
    var newPassword = (data.newPassword || "").toString();

    if (!currentPassword || !newPassword) {
      return jsonResponse({
        success: false,
        message: "currentPassword and newPassword are required"
      });
    }

    var cleanCurrentPassword = currentPassword.trim();
    var cleanNewPassword = newPassword.trim();

    if (cleanNewPassword.length < 6) {
      return jsonResponse({
        success: false,
        message: "New password must be at least 6 characters"
      });
    }

    if (cleanNewPassword === cleanCurrentPassword) {
      return jsonResponse({
        success: false,
        message: "New password must be different from current password"
      });
    }

    var sheet = getUserSheet(ss);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "User table not found"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var cols = getUserColumnIndices(sheet);
    var maxCol = Math.max(cols.id, cols.name, cols.email, cols.password, cols.createdAt, sheet.getLastColumn());
    var values = sheet.getRange(2, 1, lastRow - 1, maxCol).getValues();
    var userRowIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var row = values[i];
      var rowId = (row[cols.id - 1] || "").toString().trim();
      var rowEmail = (row[cols.email - 1] || "").toString().trim().toLowerCase();

      if (rowId === userId) {
        if (email && rowEmail && rowEmail !== email) {
          userRowIndex = -1;
        } else {
          userRowIndex = i;
        }
        break;
      }
    }

    if (userRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var storedPassword = (values[userRowIndex][cols.password - 1] || "").toString();
    if (!verifyPassword(currentPassword, storedPassword)) {
      return jsonResponse({
        success: false,
        message: "Current password is incorrect"
      });
    }

    var targetSheetRow = userRowIndex + 2;
    sheet.getRange(targetSheetRow, cols.password).setValue(hashPassword(cleanNewPassword));

    // Revoke other sessions while preserving the current session
    revokeUserSessions(ss, userId, session.tokenHash);

    return jsonResponse({
      success: true,
      message: "Password updated successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Change password error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * RESET PASSWORD (FORGOT PASSWORD FLOW)
 * Requires: email, newPassword, and a server-issued single-use resetToken (from verified OTP).
 * Strictly verifies that the OTP was verified on the server, matches resetToken (and otp if given),
 * and consumes the OTP record before updating the password hash.
 */
function handleResetPassword(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    var newPassword = (data.newPassword || "").toString();
    var resetToken = (data.resetToken || "").toString().trim();

    if (!email || !newPassword || !resetToken) {
      return jsonResponse({
        success: false,
        message: "email, resetToken, and newPassword are required"
      });
    }

    if (newPassword.trim().length < 6) {
      return jsonResponse({
        success: false,
        message: "Password must be at least 6 characters"
      });
    }

    var ss = getSpreadsheet();
    var sheet = getUserSheet(ss);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "Users sheet not found"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    var cols = getUserColumnIndices(sheet);
    var maxCol = Math.max(cols.id, cols.email, cols.password, sheet.getLastColumn());
    var values = sheet.getRange(2, 1, lastRow - 1, maxCol).getValues();
    var userRowIndex = -1;
    var userId = "";

    for (var i = 0; i < values.length; i++) {
      var rowEmail = (values[i][cols.email - 1] || "").toString().trim().toLowerCase();
      if (rowEmail === email) {
        userRowIndex = i;
        userId = (values[i][cols.id - 1] || "").toString().trim();
        break;
      }
    }

    if (userRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    // Verify OTP state & resetToken in the OTP sheet
    var otpSheet = ss.getSheetByName(OTP_SHEET);
    if (!otpSheet || otpSheet.getLastRow() <= 1 || otpSheet.getLastColumn() < 8) {
      return jsonResponse({
        success: false,
        message: "Password reset requires a verified OTP. Please verify OTP first."
      });
    }

    var otpCols = Math.min(Math.max(otpSheet.getLastColumn(), 8), otpSheet.getMaxColumns());
    var otpData = otpSheet.getRange(2, 1, otpSheet.getLastRow() - 1, otpCols).getValues();
    var nowTime = new Date().getTime();
    var verifiedOtpRowIndex = -1;
    var expectedResetTokenHash = sha256Hex(resetToken);

    // Search backwards for the newest reset OTP for this email
    for (var k = otpData.length - 1; k >= 0; k--) {
      var oEmail = (otpData[k][1] || "").toString().trim().toLowerCase();
      var oOtp = (otpData[k][2] || "").toString().trim();
      var oPurpose = (otpData[k][3] || "").toString().trim().toLowerCase();
      var oExpiresAt = new Date(otpData[k][4]).getTime();
      var oVerified = (otpData[k][5] || "").toString().trim().toUpperCase();
      var oResetTokenHash = (otpData[k][7] || "").toString().trim();

      if (oEmail === email && (oPurpose === "reset" || oPurpose === "forgotpassword")) {
        var otpMatch = true;
        if (data.otp && data.otp.toString().trim() !== "") {
          otpMatch = (oOtp === data.otp.toString().trim());
        }
        var tokenMatch = (oResetTokenHash !== "" && oResetTokenHash === expectedResetTokenHash);
        var maxValidTime = oExpiresAt + (10 * 60 * 1000);

        if (oVerified === "TRUE" && otpMatch && tokenMatch && !isNaN(oExpiresAt) && nowTime <= maxValidTime) {
          verifiedOtpRowIndex = k + 2;
          break;
        } else {
          return jsonResponse({
            success: false,
            message: "Password reset verification expired or invalid. Please request a new code."
          });
        }
      }
    }

    if (verifiedOtpRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Password reset requires a verified OTP. Please verify OTP first."
      });
    }

    // Update hashed password in Users sheet
    var targetSheetRow = userRowIndex + 2;
    sheet.getRange(targetSheetRow, cols.password).setValue(hashPassword(newPassword));

    // Consume the verified OTP record and clear its reset token
    otpSheet.getRange(verifiedOtpRowIndex, 6).setValue("CONSUMED");
    otpSheet.getRange(verifiedOtpRowIndex, 8).setValue("");

    // Revoke all active sessions for this user after password reset
    if (userId) {
      revokeUserSessions(ss, userId, null);
    }

    return jsonResponse({
      success: true,
      message: "Password reset successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Reset password error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

// =============================================================================
// REMINDERS HANDLERS
// =============================================================================

/**
 * GET REMINDERS
 * Filters strictly by UserID.
 * Reads:
 * values[i][0] = ReminderID
 * values[i][1] = UserID
 * values[i][2] = Title
 * values[i][3] = Description
 * values[i][4] = Date
 * values[i][5] = Time
 * values[i][6] = Category
 * values[i][7] = Priority
 * values[i][8] = Repeat
 * values[i][9] = Status
 * values[i][10] = CreatedAt
 * values[i][11] = UpdatedAt
 */
function handleGetReminders(params) {
  var ss = getSpreadsheet();
  var session = requireValidSession(ss, params);
  if (!session.ok) {
    return jsonResponse({
      success: false,
      unauthorized: true,
      message: session.message
    });
  }

  var userId = session.userId;
  var sheet = ss.getSheetByName(REMINDERS_SHEET);
  if (!sheet) {
    return jsonResponse({
      success: true,
      reminders: [],
      data: []
    });
  }

  var lastRow = sheet.getLastRow();
  if (lastRow <= 1) {
    return jsonResponse({
      success: true,
      reminders: [],
      data: []
    });
  }

  var maxCol = sheet.getMaxColumns();
  var lastCol = Math.min(Math.max(sheet.getLastColumn(), 1), Math.min(maxCol, 12));
  var range = sheet.getRange(2, 1, lastRow - 1, lastCol);
  var values = range.getValues();
  var displayValues = (typeof range.getDisplayValues === "function") ? range.getDisplayValues() : null;
  var tzName = getEffectiveTimeZone(ss);

  var reminders = [];

  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    var dispRow = (displayValues && displayValues[i]) ? displayValues[i] : [];
    var rowUserId = (row[1] || "").toString().trim();

    // Strictly filter by UserID
    if (rowUserId === userId) {
      var reminderId = (row[0] || "").toString().trim();
      var title = (row[2] || "").toString();
      var description = (row[3] || "").toString();
      
      var date = formatReminderDateCell(row[4], dispRow[4], tzName);
      var time = formatReminderTimeCell(row[5], dispRow[5], tzName);
      var category = (row[6] || "Personal").toString();
      var priority = (row[7] || "Medium").toString();
      var repeat = (row[8] || "None").toString();
      var status = (row[9] || "Pending").toString();
      var createdAt = formatCellString(row[10]);
      var updatedAt = formatCellString(row[11]);

      var isCompleted = (status.toLowerCase() === "completed" || status.toLowerCase() === "done");

      reminders.push({
        id: reminderId,
        ReminderID: reminderId,
        userId: rowUserId,
        UserID: rowUserId,
        title: title,
        Title: title,
        description: description,
        Description: description,
        date: date,
        Date: date,
        time: time,
        Time: time,
        category: category,
        Category: category,
        priority: priority,
        Priority: priority,
        repeat: repeat,
        Repeat: repeat,
        status: status,
        Status: status,
        completed: isCompleted,
        createdAt: createdAt,
        CreatedAt: createdAt,
        updatedAt: updatedAt,
        UpdatedAt: updatedAt
      });
    }
  }

  return jsonResponse({
    success: true,
    reminders: reminders,
    data: reminders
  });
}

/**
 * ADD REMINDER
 * Verifies that the supplied UserID actually exists in the Users sheet before creating the reminder.
 * Exact Column Mapping:
 * A = ReminderID
 * B = UserID
 * C = Title
 * D = Description
 * E = Date
 * F = Time
 * G = Category
 * H = Priority
 * I = Repeat
 * J = Status
 * K = CreatedAt
 * L = UpdatedAt
 */
function handleAddReminder(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var ss = getSpreadsheet();
    var session = requireValidSession(ss, data);
    if (!session.ok) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: session.message
      });
    }

    var userId = session.userId;
    var usersSheet = getUserSheet(ss);
    if (!usersSheet) {
      return jsonResponse({
        success: false,
        message: "Users sheet not found"
      });
    }

    // Verify UserID exists in the Users sheet
    var cols = getUserColumnIndices(usersSheet);
    var usersLastRow = usersSheet.getLastRow();
    var userExists = false;

    if (usersLastRow > 1) {
      var userIds = usersSheet.getRange(2, cols.id, usersLastRow - 1, 1).getValues();
      for (var u = 0; u < userIds.length; u++) {
        if ((userIds[u][0] || "").toString().trim() === userId) {
          userExists = true;
          break;
        }
      }
    }

    if (!userExists) {
      return jsonResponse({
        success: false,
        message: "Invalid UserID: User does not exist"
      });
    }

    var remindersSheet = ss.getSheetByName(REMINDERS_SHEET);
    if (!remindersSheet) {
      remindersSheet = ss.insertSheet(REMINDERS_SHEET);
      remindersSheet.appendRow([
        "ReminderID", "UserID", "Title", "Description", "Date", "Time",
        "Category", "Priority", "Repeat", "Status", "CreatedAt", "UpdatedAt"
      ]);
    }

    var reminderId = (data.id || data.reminderId || data.ReminderID || "").toString().trim();
    if (!reminderId) {
      reminderId = "REM-" + new Date().getTime();
    }

    var title = (data.title || data.Title || data.fullTitle || "New Reminder").toString().trim();
    var description = (data.description || data.Description || data.fullDescription || "").toString().trim();
    var date = (data.date || data.Date || "").toString().trim().replace(/^'+/, "");
    var time = (data.time || data.Time || "").toString().trim().replace(/^'+/, "");
    var category = (data.category || data.Category || "Personal").toString().trim();
    var priority = (data.priority || data.Priority || "Medium").toString().trim();
    var repeat = (data.repeat || data.Repeat || "None").toString().trim();

    var status = "Pending";
    if (data.status !== undefined && data.status !== null) {
      status = data.status.toString().trim();
    } else if (data.Status !== undefined && data.Status !== null) {
      status = data.Status.toString().trim();
    } else if (data.completed === true || data.isCompleted === true) {
      status = "Completed";
    }

    var nowIso = new Date().toISOString();
    var createdAt = (data.createdAt || data.CreatedAt || nowIso).toString();
    var updatedAt = nowIso;

    // Prefix date & time with ' so Google Sheets stores plain text instead of auto-converting to UTC/1899 Date objects
    remindersSheet.appendRow([
      reminderId,               // A: ReminderID
      userId,                   // B: UserID
      title,                    // C: Title
      description,              // D: Description
      toPlainSheetText(date),   // E: Date
      toPlainSheetText(time),   // F: Time
      category,                 // G: Category
      priority,                 // H: Priority
      repeat,                   // I: Repeat
      status,                   // J: Status
      createdAt,                // K: CreatedAt
      updatedAt                 // L: UpdatedAt
    ]);

    return jsonResponse({
      success: true,
      message: "Reminder added successfully",
      reminder: {
        id: reminderId,
        ReminderID: reminderId,
        userId: userId,
        UserID: userId,
        title: title,
        Title: title,
        description: description,
        Description: description,
        date: date,
        Date: date,
        time: time,
        Time: time,
        category: category,
        Category: category,
        priority: priority,
        Priority: priority,
        repeat: repeat,
        Repeat: repeat,
        status: status,
        Status: status,
        completed: (status.toLowerCase() === "completed"),
        createdAt: createdAt,
        updatedAt: updatedAt
      }
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Add reminder error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * UPDATE REMINDER
 * Must verify BOTH ReminderID AND UserID before changing a reminder.
 * Updates:
 * C = Title
 * D = Description
 * E = Date
 * F = Time
 * G = Category
 * H = Priority
 * I = Repeat
 * J = Status
 * L = UpdatedAt
 */
function handleUpdateReminder(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var ss = getSpreadsheet();
    var session = requireValidSession(ss, data);
    if (!session.ok) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: session.message
      });
    }

    var reminderId = (data.id || data.reminderId || data.ReminderID || "").toString().trim();
    var userId = session.userId;

    if (!reminderId) {
      return jsonResponse({
        success: false,
        message: "reminderId is required to update reminder"
      });
    }

    var sheet = ss.getSheetByName(REMINDERS_SHEET);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "Reminders sheet not found"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "Reminder not found or does not belong to this user"
      });
    }

    var lastCol = Math.max(sheet.getLastColumn(), 12);
    var values = sheet.getRange(2, 1, lastRow - 1, lastCol).getValues();
    var matchIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var rowReminderId = (values[i][0] || "").toString().trim();
      var rowUserId = (values[i][1] || "").toString().trim();

      // Verify BOTH ReminderID AND UserID
      if (rowReminderId === reminderId && rowUserId === userId) {
        matchIndex = i;
        break;
      }
    }

    if (matchIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Reminder not found or does not belong to this user"
      });
    }

    var existingRow = values[matchIndex];
    var sheetRowNum = matchIndex + 2;
    var rowRange = sheet.getRange(sheetRowNum, 1, 1, lastCol);
    var displayRow = (typeof rowRange.getDisplayValues === "function") ? rowRange.getDisplayValues()[0] : [];
    var tzName = getEffectiveTimeZone(ss);

    var title = (data.title !== undefined) ? data.title : (data.Title !== undefined ? data.Title : (data.fullTitle !== undefined ? data.fullTitle : existingRow[2]));
    var description = (data.description !== undefined) ? data.description : (data.Description !== undefined ? data.Description : (data.fullDescription !== undefined ? data.fullDescription : existingRow[3]));
    var date = (data.date !== undefined)
      ? data.date
      : (data.Date !== undefined ? data.Date : formatReminderDateCell(existingRow[4], displayRow[4], tzName));
    var time = (data.time !== undefined)
      ? data.time
      : (data.Time !== undefined ? data.Time : formatReminderTimeCell(existingRow[5], displayRow[5], tzName));
    var category = (data.category !== undefined) ? data.category : (data.Category !== undefined ? data.Category : existingRow[6]);
    var priority = (data.priority !== undefined) ? data.priority : (data.Priority !== undefined ? data.Priority : existingRow[7]);
    var repeat = (data.repeat !== undefined) ? data.repeat : (data.Repeat !== undefined ? data.Repeat : existingRow[8]);

    var status = existingRow[9];
    if (data.status !== undefined) {
      status = data.status;
    } else if (data.Status !== undefined) {
      status = data.Status;
    } else if (data.completed !== undefined) {
      status = (data.completed === true) ? "Completed" : "Pending";
    }

    var updatedAt = new Date().toISOString();

    // Update columns C through J (8 columns: C, D, E, F, G, H, I, J) preserving plain-text Date & Time
    sheet.getRange(sheetRowNum, 3, 1, 8).setValues([[
      title,
      description,
      toPlainSheetText(date),
      toPlainSheetText(time),
      category,
      priority,
      repeat,
      status
    ]]);

    // Update column L (UpdatedAt)
    sheet.getRange(sheetRowNum, 12).setValue(updatedAt);

    return jsonResponse({
      success: true,
      message: "Reminder updated successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Update reminder error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * DELETE REMINDER
 * Must verify BOTH ReminderID AND UserID before deleting the row.
 */
function handleDeleteReminder(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var ss = getSpreadsheet();
    var session = requireValidSession(ss, data);
    if (!session.ok) {
      return jsonResponse({
        success: false,
        unauthorized: true,
        message: session.message
      });
    }

    var reminderId = (data.id || data.reminderId || data.ReminderID || "").toString().trim();
    var userId = session.userId;

    if (!reminderId) {
      return jsonResponse({
        success: false,
        message: "reminderId is required to delete reminder"
      });
    }

    var sheet = ss.getSheetByName(REMINDERS_SHEET);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "Reminders sheet not found"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "Reminder not found or does not belong to this user"
      });
    }

    var values = sheet.getRange(2, 1, lastRow - 1, 2).getValues();
    var matchIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var rowReminderId = (values[i][0] || "").toString().trim();
      var rowUserId = (values[i][1] || "").toString().trim();

      // Verify BOTH ReminderID AND UserID
      if (rowReminderId === reminderId && rowUserId === userId) {
        matchIndex = i;
        break;
      }
    }

    if (matchIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Reminder not found or does not belong to this user"
      });
    }

    var sheetRowNum = matchIndex + 2;
    sheet.deleteRow(sheetRowNum);

    return jsonResponse({
      success: true,
      message: "Reminder deleted successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Delete reminder error: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

// =============================================================================
// UTILITY HELPERS
// =============================================================================

/**
 * Safely format cell values to string
 */
function formatCellString(val) {
  if (val === null || val === undefined) return "";
  if (val instanceof Date) {
    return val.toISOString();
  }
  return val.toString();
}

/**
 * Resolves the active spreadsheet timezone, falling back to DEFAULT_TIMEZONE.
 */
function getEffectiveTimeZone(ss) {
  try {
    var tz = ss && ss.getSpreadsheetTimeZone ? ss.getSpreadsheetTimeZone() : "";
    if (tz && tz.toString().trim() !== "") return tz.toString().trim();
  } catch (_) {}
  return DEFAULT_TIMEZONE;
}

/**
 * Prefixes non-empty string with an apostrophe so Google Sheets stores plain text
 * instead of auto-converting YYYY-MM-DD / h:mm AM to UTC/1899 Date objects.
 */
function toPlainSheetText(val) {
  var s = (val === null || val === undefined) ? "" : val.toString().trim();
  if (!s) return "";
  s = s.replace(/^'+/, "");
  return s ? ("'" + s) : "";
}

/**
 * Formats a Reminder Date cell cleanly as yyyy-MM-dd in the sheet timezone (never UTC-shifted).
 */
function formatReminderDateCell(rawVal, dispVal, tzName) {
  if (rawVal instanceof Date && !isNaN(rawVal.getTime())) {
    return Utilities.formatDate(rawVal, tzName || DEFAULT_TIMEZONE, "yyyy-MM-dd");
  }
  var rawStr = (rawVal !== null && rawVal !== undefined) ? rawVal.toString().trim().replace(/^'+/, "") : "";
  if (rawStr) return rawStr;
  return (dispVal !== null && dispVal !== undefined) ? dispVal.toString().trim().replace(/^'+/, "") : "";
}

/**
 * Formats a Reminder Time cell cleanly using display string first (immune to 1899 LMT offset)
 * and falling back to sheet-timezone clock formatting.
 */
function formatReminderTimeCell(rawVal, dispVal, tzName) {
  var dStr = (dispVal !== null && dispVal !== undefined) ? dispVal.toString().trim().replace(/^'+/, "") : "";
  if (dStr !== "") {
    return dStr;
  }
  if (rawVal instanceof Date && !isNaN(rawVal.getTime())) {
    return Utilities.formatDate(rawVal, tzName || DEFAULT_TIMEZONE, "hh:mm a");
  }
  return (rawVal !== null && rawVal !== undefined) ? rawVal.toString().trim().replace(/^'+/, "") : "";
}

// =============================================================================
// OTP GENERATION, STORAGE & EMAIL VERIFICATION
// =============================================================================

/**
 * Generates a random 6-digit OTP string.
 * Example: "483921"
 */
function generateOtp() {
  var code = Math.floor(100000 + Math.random() * 900000).toString();
  return code;
}

/**
 * Helper to get or create the OTP sheet with required headers:
 * A = id
 * B = email
 * C = otp
 * D = purpose
 * E = expiresAt
 * F = verified
 * G = createdAt
 * H = resetTokenHash
 */
function getOtpSheet() {
  var ss = getSpreadsheet();
  var sheet = ss.getSheetByName(OTP_SHEET);
  if (!sheet) {
    sheet = ss.insertSheet(OTP_SHEET);
    sheet.appendRow(["id", "email", "otp", "purpose", "expiresAt", "verified", "createdAt", "resetTokenHash"]);
  } else if (sheet.getLastRow() >= 1 && sheet.getLastColumn() < 8) {
    sheet.getRange(1, 8).setValue("resetTokenHash");
  }
  return sheet;
}

/**
 * Escapes HTML special characters for safe email rendering.
 */
function escapeHtml(str) {
  return (str || "")
    .toString()
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

/**
 * Project-wide Gmail/MailApp sender wrapper using Smart Reminder sender branding.
 */
function sendProjectEmail(to, subject, textBody, htmlBody) {
  var quota = MailApp.getRemainingDailyQuota();
  if (quota < 1) {
    throw new Error("Daily email quota exceeded. Please try again later.");
  }

  var mailOptions = {
    to: to,
    name: EMAIL_SENDER_NAME,
    subject: subject,
    body: textBody,
    htmlBody: htmlBody
  };

  if (EMAIL_REPLY_TO && EMAIL_REPLY_TO.trim() !== "") {
    mailOptions.replyTo = EMAIL_REPLY_TO.trim();
  }

  MailApp.sendEmail(mailOptions);
  return true;
}

/**
 * Formats a Date in DEFAULT_TIMEZONE cleanly for Gmail notifications.
 */
function formatEmailTimestamp(dateObj) {
  var d = dateObj || new Date();
  return Utilities.formatDate(d, DEFAULT_TIMEZONE, "EEE, dd MMM yyyy 'at' hh:mm a") + " IST";
}

/**
 * Shared Smart Reminder HTML email layout shell.
 * Designed for Gmail Web, Android, and iOS using the Soft Lavender (#DDD8FF / #EDEBFD)
 * & Periwinkle Purple (#6C63FF) theme from the Flutter app.
 */
function buildProjectEmailHtml(opts) {
  var preheader = escapeHtml(opts.preheader || "");
  var pillText = escapeHtml(opts.pillText || "SMART REMINDER");
  var pillBg = opts.pillBg || "#EEF2FF";
  var pillColor = opts.pillColor || "#4F46E5";
  var accentBarColor = opts.accentBarColor || "#4F46E5";
  var title = escapeHtml(opts.title || "Smart Reminder");
  var greetingHtml = opts.greetingHtml || "<p style='margin:0 0 10px 0;color:#0F172A;font-size:15px;font-weight:600;'>Hello,</p>";
  var introHtml = opts.introHtml || "";
  var mainCardHtml = opts.mainCardHtml || "";
  var closingHtml = opts.closingHtml || (
    "<p style='margin:18px 0 0 0;color:#475569;font-size:13px;line-height:1.6;'>" +
      "Best regards,<br/><strong style='color:#0F172A;'>The Smart Reminder Team</strong>" +
    "</p>"
  );
  var footerNote = escapeHtml(opts.footerNote || "");

  return (
    "<!DOCTYPE html>" +
    "<html lang='en'>" +
    "<head>" +
      "<meta charset='UTF-8' />" +
      "<meta name='viewport' content='width=device-width, initial-scale=1.0' />" +
      "<meta http-equiv='X-UA-Compatible' content='IE=edge' />" +
    "</head>" +
    "<body style='margin:0;padding:0;background-color:#F5F7FF;-webkit-text-size-adjust:100%;-ms-text-size-adjust:100%;'>" +
    "<div style='display:none;max-height:0;overflow:hidden;opacity:0;color:transparent;font-size:1px;line-height:1px;'>" + preheader + "</div>" +
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='width:100%;background-color:#F5F7FF;padding:28px 12px;font-family:-apple-system,BlinkMacSystemFont,\"Segoe UI\",Roboto,Helvetica,Arial,sans-serif;'>" +
      "<tr>" +
        "<td align='center'>" +
          "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='width:100%;max-width:560px;background-color:#FFFFFF;border:1px solid #E2E8F0;border-radius:18px;overflow:hidden;'>" +
            "<tr>" +
              "<td style='background-color:" + accentBarColor + ";background-image:linear-gradient(135deg,#4F46E5 0%,#6C63FF 100%);padding:26px 28px;text-align:center;'>" +
                "<table role='presentation' cellpadding='0' cellspacing='0' style='margin:0 auto 12px auto;'>" +
                  "<tr>" +
                    "<td style='width:48px;height:48px;background-color:#FFFFFF;border-radius:14px;text-align:center;vertical-align:middle;'>" +
                      "<span style='display:inline-block;width:28px;height:28px;line-height:28px;background-color:#4F46E5;color:#FFFFFF;border-radius:999px;font-size:15px;font-weight:700;'>&#10003;</span>" +
                    "</td>" +
                  "</tr>" +
                "</table>" +
                "<div style='font-size:21px;font-weight:700;color:#FFFFFF;letter-spacing:-0.3px;'>" + escapeHtml(EMAIL_SENDER_NAME) + "</div>" +
                "<div style='font-size:12px;color:#E0E7FF;margin-top:4px;letter-spacing:0.2px;'>" + escapeHtml(EMAIL_TAGLINE) + "</div>" +
              "</td>" +
            "</tr>" +
            "<tr>" +
              "<td style='padding:30px 28px 26px 28px;background-color:#FFFFFF;'>" +
                "<div style='margin-bottom:14px;'>" +
                  "<span style='display:inline-block;background-color:" + pillBg + ";color:" + pillColor + ";font-size:11px;font-weight:700;letter-spacing:0.8px;padding:5px 12px;border-radius:999px;'>" + pillText + "</span>" +
                "</div>" +
                "<h1 style='margin:0 0 12px 0;font-size:22px;line-height:1.3;color:#0F172A;font-weight:700;letter-spacing:-0.2px;'>" + title + "</h1>" +
                greetingHtml +
                introHtml +
                mainCardHtml +
                closingHtml +
                "<hr style='border:none;border-top:1px solid #E2E8F0;margin:22px 0 16px 0;' />" +
                "<p style='margin:0;color:#64748B;font-size:12px;line-height:1.6;'>" + footerNote + "</p>" +
              "</td>" +
            "</tr>" +
          "</table>" +
          "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='width:100%;max-width:560px;'>" +
            "<tr>" +
              "<td style='padding:16px 12px 0 12px;text-align:center;color:#64748B;font-size:11px;line-height:1.6;'>" +
                "<strong style='color:#4F46E5;'>" + escapeHtml(EMAIL_SENDER_NAME) + "</strong> &bull; " + escapeHtml(EMAIL_TAGLINE) + "<br/>" +
                "Please do not share your verification codes with anyone." +
              "</td>" +
            "</tr>" +
          "</table>" +
        "</td>" +
      "</tr>" +
    "</table>" +
    "</body>" +
    "</html>"
  );
}

/**
 * Sends a Smart Reminder branded OTP verification email to the recipient.
 * Uses clean white surface with modern blue/purple accents and inline CSS for Gmail.
 * @param {string} email
 * @param {string} otp
 * @param {string} purpose ('signup', 'login', or 'reset')
 * @param {string=} recipientName Optional display name for personalized greeting
 */
function sendOtpEmail(email, otp, purpose, recipientName) {
  var cleanPurpose = (purpose || "").toString().trim().toLowerCase();
  var expiryMins = OTP_EXPIRATION_MINUTES;

  var subject = "Smart Reminder - Verification Code";
  var pillLabel = "EMAIL VERIFICATION";
  var heading = "Verify Your Email Address";
  var welcomeLine = "Welcome to Smart Reminder.";
  var introLine = "You requested an email verification for your Smart Reminder account. Enter the verification code below in the app to continue.";
  var safetyNote = "If you did not request this email verification, you can safely ignore this email.";

  if (cleanPurpose === "signup") {
    subject = "Smart Reminder - Verify Your Email";
    pillLabel = "EMAIL VERIFICATION";
    heading = "Verify Your Email Address";
    welcomeLine = "Welcome to Smart Reminder! We are glad to have you with us.";
    introLine = "You requested an email verification to create your Smart Reminder account. Enter the code below in the app to verify your email address.";
    safetyNote = "If you did not request an account verification, you can safely ignore this email.";
  } else if (cleanPurpose === "login") {
    subject = "Smart Reminder - Login Verification Code";
    pillLabel = "SIGN-IN VERIFICATION";
    heading = "Verify Your Email Address";
    welcomeLine = "Welcome back to Smart Reminder.";
    introLine = "You requested a login verification code for your Smart Reminder account. Enter the code below in the app to confirm it is you.";
    safetyNote = "If you did not request this login verification, please ignore this email and consider updating your password.";
  } else if (cleanPurpose === "reset" || cleanPurpose === "forgotpassword") {
    subject = "Smart Reminder - Password Reset Verification Code";
    pillLabel = "PASSWORD RESET";
    heading = "Verify Your Email Address";
    welcomeLine = "Welcome back to Smart Reminder.";
    introLine = "You requested a password reset for your Smart Reminder account. Enter the verification code below in the app to verify your identity and set a new password.";
    safetyNote = "If you did not request a password reset, you can safely ignore this email — your password will remain unchanged.";
  }

  var cleanName = (recipientName || "").toString().trim();
  var greetingText = cleanName ? ("Hi " + cleanName + ",") : "Hello,";
  var safeGreeting = cleanName ? ("Hi " + escapeHtml(cleanName) + ",") : "Hello,";
  var safeOtp = escapeHtml(otp);
  var preheader = "Your Smart Reminder verification code is " + safeOtp + ". It expires in " + expiryMins + " minutes.";

  var mainCardHtml =
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background-color:#EEF2FF;border:1px solid #C7D2FE;border-radius:16px;margin:0 0 18px 0;'>" +
      "<tr>" +
        "<td style='padding:22px 16px;text-align:center;'>" +
          "<div style='font-size:11px;font-weight:700;letter-spacing:1px;color:#4F46E5;text-transform:uppercase;margin-bottom:12px;'>Your Verification Code</div>" +
          "<div style='display:inline-block;background-color:#FFFFFF;border:2px solid #6C63FF;border-radius:12px;padding:14px 18px;'>" +
            "<span style='display:inline-block;white-space:nowrap;font-family:ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,\"Courier New\",monospace;font-size:30px;font-weight:800;letter-spacing:6px;padding-left:6px;color:#312E81;font-variant-numeric:tabular-nums;'>" + safeOtp + "</span>" +
          "</div>" +
          "<div style='margin-top:14px;font-size:13px;font-weight:600;color:#4338CA;'>" +
            "Expires in " + expiryMins + " minutes" +
          "</div>" +
        "</td>" +
      "</tr>" +
    "</table>" +
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background-color:#F8FAFC;border-left:4px solid #6C63FF;border-radius:8px;margin:0 0 6px 0;'>" +
      "<tr>" +
        "<td style='padding:14px 16px;'>" +
          "<div style='font-size:13px;font-weight:700;color:#0F172A;margin-bottom:4px;'>Security Notice</div>" +
          "<div style='font-size:13px;color:#475569;line-height:1.55;'>" +
            "This verification code is valid for <strong>" + expiryMins + " minutes</strong>. Never share this code with anyone — Smart Reminder will never ask for it by email, phone, or message." +
          "</div>" +
        "</td>" +
      "</tr>" +
    "</table>";

  var htmlBody = buildProjectEmailHtml({
    preheader: preheader,
    pillText: pillLabel,
    pillBg: "#EEF2FF",
    pillColor: "#4F46E5",
    accentBarColor: "#4F46E5",
    title: heading,
    greetingHtml: "<p style='margin:0 0 8px 0;color:#0F172A;font-size:15px;font-weight:600;'>" + safeGreeting + "</p>" +
      "<p style='margin:0 0 8px 0;color:#334155;font-size:14px;font-weight:500;'>" + escapeHtml(welcomeLine) + "</p>",
    introHtml: "<p style='margin:0 0 22px 0;color:#475569;font-size:14px;line-height:1.6;'>" + escapeHtml(introLine) + "</p>",
    mainCardHtml: mainCardHtml,
    footerNote: safetyNote
  });

  var body =
    EMAIL_SENDER_NAME + " - " + EMAIL_TAGLINE + "\n\n" +
    greetingText + "\n" +
    welcomeLine + "\n\n" +
    introLine + "\n\n" +
    "Your Smart Reminder verification code is: " + otp + "\n" +
    "This code expires in " + expiryMins + " minutes.\n\n" +
    "Security Warning: Never share this verification code with anyone.\n\n" +
    "Best regards,\n" +
    "The Smart Reminder Team\n\n" +
    safetyNote;

  return sendProjectEmail(email, subject, body, htmlBody);
}

/**
 * Sends a branded Sign-In Alert / Login Confirmation email after successful login.
 */
function sendLoginAlertEmail(email, recipientName, loginTime) {
  var cleanName = (recipientName || "").toString().trim();
  var greetingText = cleanName ? ("Hi " + cleanName + ",") : "Hello,";
  var safeGreeting = cleanName ? ("Hi " + escapeHtml(cleanName) + ",") : "Hello,";
  var timeLabel = formatEmailTimestamp(loginTime || new Date());
  var subject = "Smart Reminder - New Sign-In to Your Account";
  var preheader = "Your Smart Reminder account was signed in on " + timeLabel + ".";

  var mainCardHtml =
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background-color:#F8F9FE;border:1px solid #E2E8F0;border-radius:14px;margin:0 0 18px 0;'>" +
      "<tr>" +
        "<td style='padding:16px 18px;'>" +
          "<table role='presentation' width='100%' cellpadding='0' cellspacing='0'>" +
            "<tr>" +
              "<td style='padding:0 0 10px 0;font-size:12px;color:#6B6F8D;font-weight:600;width:110px;'>Account</td>" +
              "<td style='padding:0 0 10px 0;font-size:13px;color:#0F172A;font-weight:600;'>" + escapeHtml(email) + "</td>" +
            "</tr>" +
            "<tr>" +
              "<td style='padding:0 0 10px 0;font-size:12px;color:#6B6F8D;font-weight:600;'>Signed in at</td>" +
              "<td style='padding:0 0 10px 0;font-size:13px;color:#0F172A;font-weight:600;'>" + escapeHtml(timeLabel) + "</td>" +
            "</tr>" +
            "<tr>" +
              "<td style='padding:0;font-size:12px;color:#6B6F8D;font-weight:600;'>Session status</td>" +
              "<td style='padding:0;font-size:13px;color:#065F46;font-weight:700;'>" +
                "<span style='color:#10B981;font-size:14px;'>&#9679;</span>&nbsp;Verified &amp; Active" +
              "</td>" +
            "</tr>" +
          "</table>" +
        "</td>" +
      "</tr>" +
    "</table>" +
    "<div style='background-color:#EDEBFD;border:1px solid #DDD8FF;border-radius:12px;padding:14px 16px;'>" +
      "<p style='margin:0;color:#475569;font-size:13px;line-height:1.55;'>" +
        "<strong style='color:#4F46E5;'>Wasn&#39;t you?</strong> Open the Smart Reminder app and use <strong style='color:#0F172A;'>Change Password</strong> or <strong style='color:#0F172A;'>Forgot Password</strong> immediately to secure your account and sign out older sessions." +
      "</p>" +
    "</div>";

  var htmlBody = buildProjectEmailHtml({
    preheader: preheader,
    pillText: "SIGN-IN CONFIRMED",
    pillBg: "#D1FAE5",
    pillColor: "#065F46",
    accentBarColor: "#6C63FF",
    title: "You're signed in to Smart Reminder",
    greetingHtml: "<p style='margin:0 0 8px 0;color:#0F172A;font-size:15px;font-weight:600;'>" + safeGreeting + "</p>",
    introHtml: "<p style='margin:0 0 20px 0;color:#475569;font-size:14px;line-height:1.6;'>We noticed a new sign-in to your Smart Reminder account. If this was you, no action is needed.</p>",
    mainCardHtml: mainCardHtml,
    footerNote: "You are receiving this security email because login alerts are enabled for your Smart Reminder account."
  });

  var body =
    EMAIL_SENDER_NAME + " - " + EMAIL_TAGLINE + "\n\n" +
    greetingText + "\n\n" +
    "Your Smart Reminder account was just signed in.\n" +
    "Account: " + email + "\n" +
    "Signed in at: " + timeLabel + "\n" +
    "Status: Verified & Active\n\n" +
    "If this was you, no action is needed. If you didn't sign in, open Smart Reminder and reset or change your password immediately.";

  return sendProjectEmail(email, subject, body, htmlBody);
}

/**
 * Sends a branded Welcome / Account Created confirmation email after signup completes.
 */
function sendAccountCreatedEmail(email, recipientName, userId) {
  var cleanName = (recipientName || "").toString().trim();
  var greetingText = cleanName ? ("Hi " + cleanName + ",") : "Hello,";
  var safeGreeting = cleanName ? ("Hi " + escapeHtml(cleanName) + ",") : "Hello,";
  var subject = "Welcome to Smart Reminder - Your Account Is Ready";
  var preheader = "Welcome to Smart Reminder! Your account is verified and ready to use.";

  var mainCardHtml =
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0' style='background-color:#F8F9FE;border:1px solid #E2E8F0;border-radius:14px;margin:0 0 20px 0;'>" +
      "<tr>" +
        "<td style='padding:16px 18px;'>" +
          "<table role='presentation' width='100%' cellpadding='0' cellspacing='0'>" +
            "<tr>" +
              "<td style='padding:0 0 10px 0;font-size:12px;color:#6B6F8D;font-weight:600;width:105px;'>Name</td>" +
              "<td style='padding:0 0 10px 0;font-size:13px;color:#0F172A;font-weight:600;'>" + escapeHtml(cleanName || "Smart Reminder User") + "</td>" +
            "</tr>" +
            "<tr>" +
              "<td style='padding:0 0 10px 0;font-size:12px;color:#6B6F8D;font-weight:600;'>Email</td>" +
              "<td style='padding:0 0 10px 0;font-size:13px;color:#0F172A;font-weight:600;'>" + escapeHtml(email) + "</td>" +
            "</tr>" +
            (userId
              ? ("<tr>" +
                  "<td style='padding:0;font-size:12px;color:#6B6F8D;font-weight:600;'>Account ID</td>" +
                  "<td style='padding:0;font-size:12px;color:#4F46E5;font-family:ui-monospace,SFMono-Regular,Menlo,Monaco,Consolas,monospace;font-weight:700;'>" + escapeHtml(userId) + "</td>" +
                "</tr>")
              : "") +
          "</table>" +
        "</td>" +
      "</tr>" +
    "</table>" +
    "<div style='font-size:13px;font-weight:700;color:#0F172A;margin-bottom:10px;'>Get started in Smart Reminder</div>" +
    "<table role='presentation' width='100%' cellpadding='0' cellspacing='0'>" +
      "<tr>" +
        "<td style='padding:0 0 10px 0;vertical-align:top;width:28px;'>" +
          "<span style='display:inline-block;width:20px;height:20px;line-height:20px;text-align:center;background-color:#EDEBFD;color:#6C63FF;border-radius:999px;font-size:11px;font-weight:700;'>1</span>" +
        "</td>" +
        "<td style='padding:0 0 10px 0;font-size:13px;color:#475569;line-height:1.45;'>" +
          "<strong style='color:#0F172A;'>Smart Alarms &amp; Voice Alerts:</strong> Full-screen alarms and spoken medicine announcements keep you on track." +
        "</td>" +
      "</tr>" +
      "<tr>" +
        "<td style='padding:0 0 10px 0;vertical-align:top;width:28px;'>" +
          "<span style='display:inline-block;width:20px;height:20px;line-height:20px;text-align:center;background-color:#EDEBFD;color:#6C63FF;border-radius:999px;font-size:11px;font-weight:700;'>2</span>" +
        "</td>" +
        "<td style='padding:0 0 10px 0;font-size:13px;color:#475569;line-height:1.45;'>" +
          "<strong style='color:#0F172A;'>Flexible Schedules:</strong> Create Daily, Weekly, Monthly, or Custom day repeats tailored to your routine." +
        "</td>" +
      "</tr>" +
      "<tr>" +
        "<td style='padding:0;vertical-align:top;width:28px;'>" +
          "<span style='display:inline-block;width:20px;height:20px;line-height:20px;text-align:center;background-color:#EDEBFD;color:#6C63FF;border-radius:999px;font-size:11px;font-weight:700;'>3</span>" +
        "</td>" +
        "<td style='padding:0;font-size:13px;color:#475569;line-height:1.45;'>" +
          "<strong style='color:#0F172A;'>Reliable Offline Sync:</strong> Check off reminders anytime offline; updates sync automatically when reconnected." +
        "</td>" +
      "</tr>" +
    "</table>";

  var htmlBody = buildProjectEmailHtml({
    preheader: preheader,
    pillText: "ACCOUNT CREATED",
    pillBg: "#D1FAE5",
    pillColor: "#065F46",
    accentBarColor: "#10B981",
    title: "Welcome to Smart Reminder!",
    greetingHtml: "<p style='margin:0 0 8px 0;color:#0F172A;font-size:15px;font-weight:600;'>" + safeGreeting + "</p>",
    introHtml: "<p style='margin:0 0 20px 0;color:#475569;font-size:14px;line-height:1.6;'>Your email has been verified and your Smart Reminder account is now active. Sign in anytime in the app to start organizing your reminders.</p>",
    mainCardHtml: mainCardHtml,
    footerNote: "Need help? Re-open the Smart Reminder app anytime to manage your notifications, alarm mode, and profile."
  });

  var body =
    EMAIL_SENDER_NAME + " - " + EMAIL_TAGLINE + "\n\n" +
    greetingText + "\n\n" +
    "Welcome to Smart Reminder! Your email is verified and your account is ready.\n\n" +
    "Account Details:\n" +
    "- Name: " + (cleanName || "Smart Reminder User") + "\n" +
    "- Email: " + email + "\n" +
    (userId ? ("- Account ID: " + userId + "\n") : "") + "\n" +
    "Open the Smart Reminder app to sign in and create your first reminder.\n\n" +
    "Never miss what matters!";

  return sendProjectEmail(email, subject, body, htmlBody);
}

/**
 * Helper to test the Smart Reminder OTP email sender directly from the Apps Script editor.
 * Sends a sample OTP email to [recipientEmail] (defaults to the active Apps Script owner).
 */
function testSmartReminderEmailSender(recipientEmail) {
  var target = (recipientEmail || "").toString().trim();
  if (!target) {
    target = Session.getActiveUser().getEmail() || Session.getEffectiveUser().getEmail();
  }
  if (!target) {
    throw new Error("Please pass a recipient email address to testSmartReminderEmailSender.");
  }
  sendOtpEmail(target, "278119", "reset", "Neetya");
  return "Sample Smart Reminder OTP email sent to " + target;
}

/**
 * Helper to send all 3 Smart Reminder email designs (Password Reset OTP, Login Alert,
 * and Account Creation Welcome) directly from the Apps Script editor for Gmail preview.
 */
function testAllSmartReminderEmails(recipientEmail) {
  var target = (recipientEmail || "").toString().trim();
  if (!target) {
    target = Session.getActiveUser().getEmail() || Session.getEffectiveUser().getEmail();
  }
  if (!target) {
    throw new Error("Please pass a recipient email address to testAllSmartReminderEmails.");
  }
  sendOtpEmail(target, "278119", "reset", "Neetya");
  sendLoginAlertEmail(target, "Neetya", new Date());
  sendAccountCreatedEmail(target, "Neetya", "USR-DEMO-001");
  return "Sent OTP, Login Alert, and Account Created emails to " + target;
}

/**
 * Helper to invalidate older unverified OTP records for the given email and purpose
 */
function invalidateOlderOtps(otpSheet, email, purpose) {
  var lastRow = otpSheet.getLastRow();
  if (lastRow <= 1) return;
  var rows = otpSheet.getRange(2, 1, lastRow - 1, 7).getValues();
  for (var i = 0; i < rows.length; i++) {
    var rEmail = (rows[i][1] || "").toString().trim().toLowerCase();
    var rPurpose = (rows[i][3] || "").toString().trim().toLowerCase();
    var rVerified = (rows[i][5] || "").toString().trim().toUpperCase();
    if (rEmail === email && rPurpose === purpose && rVerified !== "CONSUMED") {
      otpSheet.getRange(i + 2, 6).setValue("INVALID");
    }
  }
}

/**
 * SEND SIGNUP OTP
 * Validates that email is not already registered.
 * Invalidates older unverified signup OTPs for this email.
 * Generates a 6-digit OTP, stores it in the OTP sheet, and emails the user.
 */
function handleSendSignupOtp(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    if (!email) {
      return jsonResponse({
        success: false,
        message: "Email is required"
      });
    }

    var ss = getSpreadsheet();
    var usersSheet = getUserSheet(ss);
    if (usersSheet && usersSheet.getLastRow() > 1) {
      var cols = getUserColumnIndices(usersSheet);
      var emailValues = usersSheet.getRange(2, cols.email, usersSheet.getLastRow() - 1, 1).getValues();
      for (var i = 0; i < emailValues.length; i++) {
        if ((emailValues[i][0] || "").toString().trim().toLowerCase() === email) {
          return jsonResponse({
            success: false,
            message: "Email is already registered"
          });
        }
      }
    }

    var otpSheet = getOtpSheet();
    invalidateOlderOtps(otpSheet, email, "signup");

    var otp = generateOtp();
    var otpId = "OTP-" + new Date().getTime();
    var now = new Date();
    var expiresAt = new Date(now.getTime() + OTP_EXPIRATION_MINUTES * 60 * 1000).toISOString();
    var createdAt = now.toISOString();

    // Store in OTP sheet (prepend ' to preserve full string)
    otpSheet.appendRow([otpId, email, "'" + otp, "signup", expiresAt, "FALSE", createdAt, ""]);

    sendOtpEmail(email, otp, "signup", (data.name || "").toString().trim());

    return jsonResponse({
      success: true,
      message: "Signup OTP sent successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Failed to send signup OTP: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * SEND LOGIN OTP
 * Confirms the user exists in the Users sheet.
 * Invalidates older unverified login OTPs for this email.
 * Generates a 6-digit OTP, stores it in the OTP sheet, and emails the user.
 */
function handleSendLoginOtp(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    if (!email) {
      return jsonResponse({
        success: false,
        message: "Email is required"
      });
    }

    var ss = getSpreadsheet();
    var usersSheet = getUserSheet(ss);
    if (!usersSheet || usersSheet.getLastRow() <= 1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var cols = getUserColumnIndices(usersSheet);
    var maxCol = Math.max(cols.name, cols.email, usersSheet.getLastColumn());
    var rows = usersSheet.getRange(2, 1, usersSheet.getLastRow() - 1, maxCol).getValues();
    var userExists = false;
    var userName = "";
    for (var i = 0; i < rows.length; i++) {
      if ((rows[i][cols.email - 1] || "").toString().trim().toLowerCase() === email) {
        userExists = true;
        userName = (rows[i][cols.name - 1] || "").toString().trim();
        break;
      }
    }

    if (!userExists) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var otpSheet = getOtpSheet();
    invalidateOlderOtps(otpSheet, email, "login");

    var otp = generateOtp();
    var otpId = "OTP-" + new Date().getTime();
    var now = new Date();
    var expiresAt = new Date(now.getTime() + OTP_EXPIRATION_MINUTES * 60 * 1000).toISOString();
    var createdAt = now.toISOString();

    // Store in OTP sheet
    otpSheet.appendRow([otpId, email, "'" + otp, "login", expiresAt, "FALSE", createdAt, ""]);

    sendOtpEmail(email, otp, "login", userName);

    return jsonResponse({
      success: true,
      message: "Login OTP sent successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Failed to send login OTP: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * SEND RESET OTP (FORGOT PASSWORD)
 * Confirms the email exists in the Users sheet.
 * Invalidates older unverified reset OTPs for this email.
 * Generates a 6-digit OTP, stores it in the OTP sheet with purpose 'reset', and emails the user.
 */
function handleSendResetOtp(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    if (!email) {
      return jsonResponse({
        success: false,
        message: "Email is required"
      });
    }

    var ss = getSpreadsheet();
    var usersSheet = getUserSheet(ss);
    if (!usersSheet || usersSheet.getLastRow() <= 1) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    var cols = getUserColumnIndices(usersSheet);
    var maxCol = Math.max(cols.name, cols.email, usersSheet.getLastColumn());
    var rows = usersSheet.getRange(2, 1, usersSheet.getLastRow() - 1, maxCol).getValues();
    var userExists = false;
    var userName = "";
    for (var i = 0; i < rows.length; i++) {
      if ((rows[i][cols.email - 1] || "").toString().trim().toLowerCase() === email) {
        userExists = true;
        userName = (rows[i][cols.name - 1] || "").toString().trim();
        break;
      }
    }

    if (!userExists) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    var otpSheet = getOtpSheet();
    invalidateOlderOtps(otpSheet, email, "reset");

    var otp = generateOtp();
    var otpId = "OTP-" + new Date().getTime();
    var now = new Date();
    var expiresAt = new Date(now.getTime() + OTP_EXPIRATION_MINUTES * 60 * 1000).toISOString();
    var createdAt = now.toISOString();

    // Store in OTP sheet with purpose = 'reset'
    otpSheet.appendRow([otpId, email, "'" + otp, "reset", expiresAt, "FALSE", createdAt, ""]);

    sendOtpEmail(email, otp, "reset", userName);

    return jsonResponse({
      success: true,
      message: "Password reset OTP sent successfully"
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Failed to send reset OTP: " + err.toString()
    });
  } finally {
    lock.releaseLock();
  }
}

/**
 * VERIFY OTP
 * Validates email, otp, and purpose ('signup', 'login', or 'reset').
 * Finds the newest active OTP record for the email and purpose.
 * Marks verified = TRUE upon success.
 * Never returns the OTP.
 */
function handleVerifyOtp(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    var otp = (data.otp || "").toString().trim();
    var purpose = (data.purpose || "").toString().trim().toLowerCase();

    if (purpose === "forgotpassword") {
      purpose = "reset";
    }

    if (!email || !otp || !purpose) {
      return jsonResponse({
        success: false,
        message: "Invalid or expired OTP"
      });
    }

    if (purpose !== "signup" && purpose !== "login" && purpose !== "reset") {
      return jsonResponse({
        success: false,
        message: "Invalid or expired OTP"
      });
    }

    var ss = getSpreadsheet();
    var sheet = ss.getSheetByName(OTP_SHEET);
    if (!sheet) {
      return jsonResponse({
        success: false,
        message: "Invalid or expired OTP"
      });
    }

    var lastRow = sheet.getLastRow();
    if (lastRow <= 1) {
      return jsonResponse({
        success: false,
        message: "Invalid or expired OTP"
      });
    }

    var values = sheet.getRange(2, 1, lastRow - 1, 7).getValues();
    var nowTime = new Date().getTime();
    var matchedRowIndex = -1;

    // Search backwards (newest record first)
    for (var i = values.length - 1; i >= 0; i--) {
      var rowEmail = (values[i][1] || "").toString().trim().toLowerCase();
      var rowOtp = (values[i][2] || "").toString().trim();
      var rowPurpose = (values[i][3] || "").toString().trim().toLowerCase();
      var rowExpiresAt = new Date(values[i][4]).getTime();
      var rowVerified = (values[i][5] || "").toString().trim().toUpperCase();

      if (rowEmail === email && rowPurpose === purpose) {
        // Only an unverified active record can be verified
        if (rowVerified === "FALSE" || rowVerified === "") {
          if (!isNaN(rowExpiresAt) && nowTime <= rowExpiresAt) {
            if (rowOtp === otp) {
              matchedRowIndex = i + 2; // 1-indexed sheet row number
              break;
            } else {
              // Code mismatch on the newest active OTP
              return jsonResponse({
                success: false,
                message: "Invalid or expired OTP"
              });
            }
          } else {
            // Expired OTP
            return jsonResponse({
              success: false,
              message: "Invalid or expired OTP"
            });
          }
        } else {
          // Already verified, consumed, or invalidated
          return jsonResponse({
            success: false,
            message: "Invalid or expired OTP"
          });
        }
      }
    }

    if (matchedRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Invalid or expired OTP"
      });
    }

    // Mark verified = TRUE and issue single-use resetToken when purpose === "reset"
    sheet.getRange(matchedRowIndex, 6).setValue("TRUE");
    var responseObj = {
      success: true,
      message: "OTP verified successfully"
    };
    if (purpose === "reset") {
      if (sheet.getLastColumn() < 8) {
        sheet.getRange(1, 8).setValue("resetTokenHash");
      }
      var resetToken = generateOpaqueToken();
      sheet.getRange(matchedRowIndex, 8).setValue(sha256Hex(resetToken));
      responseObj.resetToken = resetToken;
    }

    return jsonResponse(responseObj);
  } catch (err) {
    return jsonResponse({
      success: false,
      message: "Invalid or expired OTP"
    });
  } finally {
    lock.releaseLock();
  }
}

// =============================================================================
// SCHEDULED ONESIGNAL PUSH NOTIFICATIONS ENGINE
// =============================================================================

/**
 * Helper to get or create the NotificationLog sheet for duplicate prevention
 * and delivery tracking.
 * Schema:
 * A = NotificationID
 * B = ReminderID
 * C = UserID
 * D = ScheduledKey (Unique occurrence key: ReminderID_YYYY-MM-DD)
 * E = AttemptTimestamp
 * F = Status ('ATTEMPTING', 'SENT', 'FAILED', 'SKIPPED')
 * G = Details
 * H = OneSignalNotificationId
 */
function getNotificationLogSheet() {
  var ss = getSpreadsheet();
  var sheet = ss.getSheetByName(NOTIFICATION_LOG_SHEET);
  if (!sheet) {
    sheet = ss.insertSheet(NOTIFICATION_LOG_SHEET);
    sheet.appendRow([
      "NotificationID",
      "ReminderID",
      "UserID",
      "ScheduledKey",
      "AttemptTimestamp",
      "Status",
      "Details",
      "OneSignalNotificationId"
    ]);
  }
  return sheet;
}

/**
 * Temporary read-only diagnostic function to inspect existing Reminder Date/Time
 * formats in Google Sheets without exposing sensitive user credentials.
 * Checks a maximum of 5 sample rows.
 * 
 * Run from Apps Script editor: Select 'diagnoseReminderDateTimeFormat' and click 'Run'.
 */
function diagnoseReminderDateTimeFormat() {
  var ss = getSpreadsheet();
  var sheet = ss.getSheetByName(REMINDERS_SHEET);
  if (!sheet) {
    Logger.log("[DIAGNOSTIC] Reminders sheet not found.");
    return { success: false, message: "Reminders sheet not found" };
  }

  var lastRow = sheet.getLastRow();
  if (lastRow <= 1) {
    Logger.log("[DIAGNOSTIC] Reminders sheet has no data rows.");
    return { success: true, count: 0, samples: [] };
  }

  var numRows = Math.min(lastRow - 1, 5);
  var rawValues = sheet.getRange(2, 1, numRows, 12).getValues();
  var displayValues = sheet.getRange(2, 1, numRows, 12).getDisplayValues();

  var samples = [];
  Logger.log("=== REMINDER DATE/TIME DIAGNOSTIC REPORT (MAX 5 ROWS) ===");

  for (var i = 0; i < numRows; i++) {
    var rawRow = rawValues[i];
    var dispRow = displayValues[i];

    var reminderId = (rawRow[0] || "").toString().trim();
    var dateRaw = rawRow[4];
    var timeRaw = rawRow[5];
    var dateDisp = dispRow[4];
    var timeDisp = dispRow[5];
    var repeat = (dispRow[8] || "None").toString();
    var status = (dispRow[9] || "Pending").toString();

    var dateType = (dateRaw instanceof Date) ? "DateObject" : typeof dateRaw;
    var timeType = (timeRaw instanceof Date) ? "DateObject" : typeof timeRaw;

    var dateRawStr = (dateRaw instanceof Date) ? dateRaw.toISOString() : (dateRaw !== null && dateRaw !== undefined ? dateRaw.toString() : "");
    var timeRawStr = (timeRaw instanceof Date) ? timeRaw.toISOString() : (timeRaw !== null && timeRaw !== undefined ? timeRaw.toString() : "");

    var parsed = parseReminderDateTimeIST(dateRaw, timeRaw, dateDisp, timeDisp);

    var sample = {
      rowIndex: i + 2,
      reminderId: reminderId,
      dateCell: {
        rawType: dateType,
        rawValue: dateRawStr,
        displayValue: dateDisp
      },
      timeCell: {
        rawType: timeType,
        rawValue: timeRawStr,
        displayValue: timeDisp
      },
      repeat: repeat,
      status: status,
      parsedIST: parsed
    };

    samples.push(sample);
    Logger.log("Row " + (i + 2) + " [" + reminderId + "]: Date(Type=" + dateType + ", Raw=" + dateRawStr + ", Disp='" + dateDisp + "') | Time(Type=" + timeType + ", Raw=" + timeRawStr + ", Disp='" + timeDisp + "') | Repeat=" + repeat + " | Status=" + status + " | ParsedIST=" + JSON.stringify(parsed));
  }

  Logger.log("=== END OF DIAGNOSTIC REPORT ===");
  return {
    success: true,
    sampleCount: samples.length,
    samples: samples
  };
}

/**
 * Safely parses Date and Time cell values (both raw and displayed) into
 * exact Year, Month, Day, Hour (0-23), and Minute (0-59) in Asia/Kolkata timezone.
 * Handles both JS Date objects and formatted text strings without accidental UTC shift.
 */
function parseReminderDateTimeIST(dateRaw, timeRaw, dateDisp, timeDisp) {
  var year = null, month = null, day = null;
  var hour = null, minute = null;

  // 1. Parse Date Component
  if (dateRaw instanceof Date) {
    // Format in Asia/Kolkata timezone to avoid UTC offset shifts
    year = parseInt(Utilities.formatDate(dateRaw, DEFAULT_TIMEZONE, "yyyy"), 10);
    month = parseInt(Utilities.formatDate(dateRaw, DEFAULT_TIMEZONE, "MM"), 10);
    day = parseInt(Utilities.formatDate(dateRaw, DEFAULT_TIMEZONE, "dd"), 10);
  } else {
    var dStr = (dateDisp || (dateRaw ? dateRaw.toString() : "")).trim();
    if (dStr) {
      // Format: YYYY-MM-DD or YYYY/MM/DD
      var matchIso = dStr.match(/^(\d{4})[-/](\d{1,2})[-/](\d{1,2})/);
      if (matchIso) {
        year = parseInt(matchIso[1], 10);
        month = parseInt(matchIso[2], 10);
        day = parseInt(matchIso[3], 10);
      } else {
        // Format: DD-MM-YYYY or DD/MM/YYYY
        var matchDmy = dStr.match(/^(\d{1,2})[-/](\d{1,2})[-/](\d{4})/);
        if (matchDmy) {
          day = parseInt(matchDmy[1], 10);
          month = parseInt(matchDmy[2], 10);
          year = parseInt(matchDmy[3], 10);
        } else {
          // Format: DD Mon YYYY (e.g., 22 Oct 2026 or Oct 22, 2026)
          var matchText = dStr.match(/(?:(\d{1,2})\s+)?([A-Za-z]{3,9})\s+(\d{1,2})?,?\s+(\d{4})/);
          if (matchText) {
            year = parseInt(matchText[4], 10);
            var mName = matchText[2].substring(0, 3).toLowerCase();
            var months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
            var mIdx = months.indexOf(mName);
            if (mIdx !== -1) month = mIdx + 1;
            day = parseInt(matchText[1] || matchText[3] || "1", 10);
          }
        }
      }
    }
  }

  // 2. Parse Time Component
  var tStr = (timeDisp || (timeRaw ? timeRaw.toString() : "")).trim();
  if (tStr) {
    // 12-hour AM/PM format: e.g. "10:30 AM", "02:15 PM"
    var matchAmPm = tStr.match(/^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)$/i);
    if (matchAmPm) {
      var h = parseInt(matchAmPm[1], 10);
      var m = parseInt(matchAmPm[2], 10);
      var isPm = matchAmPm[3].toUpperCase() === "PM";
      if (isPm && h < 12) h += 12;
      if (!isPm && h === 12) h = 0;
      hour = h;
      minute = m;
    } else {
      // 24-hour format: e.g. "14:30", "09:00"
      var match24 = tStr.match(/^(\d{1,2}):(\d{2})(?::\d{2})?$/);
      if (match24) {
        hour = parseInt(match24[1], 10);
        minute = parseInt(match24[2], 10);
      }
    }
  }

  // Fallback for native Date time cell if string matching didn't yield time
  if ((hour === null || minute === null) && (timeRaw instanceof Date)) {
    hour = parseInt(Utilities.formatDate(timeRaw, DEFAULT_TIMEZONE, "HH"), 10);
    minute = parseInt(Utilities.formatDate(timeRaw, DEFAULT_TIMEZONE, "mm"), 10);
  }

  if (year !== null && month !== null && day !== null && hour !== null && minute !== null) {
    return {
      year: year,
      month: month,
      day: day,
      hour: hour,
      minute: minute
    };
  }

  return null;
}

/**
 * Checks if a specific weekday token appears in a repeat pattern string.
 */
function matchesCustomRepeatWeekday(repeatStr, targetWeekdayShort) {
  if (!repeatStr) return false;
  var lower = repeatStr.toLowerCase();
  var target = targetWeekdayShort.toLowerCase();
  return lower.indexOf(target) !== -1;
}

/**
 * Evaluates whether a reminder occurrence is due right now in Asia/Kolkata.
 * Allows a 10-minute past window and 1-minute future leeway to handle approximate
 * Apps Script trigger execution times.
 */
function evaluateReminderDue(parsedDateTime, repeatStr, nowIst) {
  if (!parsedDateTime) return { isDue: false, reason: "INVALID_DATETIME" };

  var rHour = parsedDateTime.hour;
  var rMin = parsedDateTime.minute;
  var rYear = parsedDateTime.year;
  var rMonth = parsedDateTime.month;
  var rDay = parsedDateTime.day;

  var nowYear = nowIst.year;
  var nowMonth = nowIst.month;
  var nowDay = nowIst.day;
  var nowHour = nowIst.hour;
  var nowMin = nowIst.minute;
  var nowWeekdayShort = nowIst.weekdayShort; // "MON", "TUE", etc.
  var nowWeekdayInt = nowIst.weekdayInt; // 1 = Monday .. 7 = Sunday

  // Calculate difference in minutes from scheduled time
  var reminderTotalMin = rHour * 60 + rMin;
  var nowTotalMin = nowHour * 60 + nowMin;
  var diffMinutes = nowTotalMin - reminderTotalMin;

  // Window: due if within [now - 10 min, now + 1 min]
  var withinTimeWindow = (diffMinutes >= -1 && diffMinutes <= 10);
  if (!withinTimeWindow) {
    return { isDue: false, reason: "TIME_NOT_IN_WINDOW" };
  }

  var cleanRepeat = (repeatStr || "None").toString().trim().toLowerCase();
  var pad = function(n) { return (n < 10 ? "0" : "") + n; };
  var todayDateStr = nowYear + "-" + pad(nowMonth) + "-" + pad(nowDay);

  // Repeating reminders must not fire before their start date
  var startDateKey = rYear * 10000 + rMonth * 100 + rDay;
  var nowDateKey = nowYear * 10000 + nowMonth * 100 + nowDay;
  if (nowDateKey < startDateKey) {
    return { isDue: false, reason: "BEFORE_START_DATE" };
  }

  // 1. None: exact date match
  if (cleanRepeat === "none" || cleanRepeat === "") {
    if (rYear === nowYear && rMonth === nowMonth && rDay === nowDay) {
      return {
        isDue: true,
        occurrenceDateStr: todayDateStr,
        scheduledTimeStr: pad(rHour) + ":" + pad(rMin)
      };
    }
    return { isDue: false, reason: "DATE_DOES_NOT_MATCH" };
  }

  // 2. Daily: every day
  if (cleanRepeat === "daily") {
    return {
      isDue: true,
      occurrenceDateStr: todayDateStr,
      scheduledTimeStr: pad(rHour) + ":" + pad(rMin)
    };
  }

  // 3. Weekly: same weekday as the scheduled date
  if (cleanRepeat === "weekly") {
    // Determine weekday of original scheduled date
    var origDate = new Date(rYear, rMonth - 1, rDay);
    var origWeekdayInt = parseInt(Utilities.formatDate(origDate, DEFAULT_TIMEZONE, "u"), 10);
    if (origWeekdayInt === nowWeekdayInt) {
      return {
        isDue: true,
        occurrenceDateStr: todayDateStr,
        scheduledTimeStr: pad(rHour) + ":" + pad(rMin)
      };
    }
    return { isDue: false, reason: "WEEKDAY_DOES_NOT_MATCH" };
  }

  // 4. Monthly: same day of month
  if (cleanRepeat === "monthly") {
    var maxDaysInMonth = new Date(nowYear, nowMonth, 0).getDate();
    var targetDay = (rDay > maxDaysInMonth) ? maxDaysInMonth : rDay;
    if (nowDay === targetDay) {
      return {
        isDue: true,
        occurrenceDateStr: todayDateStr,
        scheduledTimeStr: pad(rHour) + ":" + pad(rMin)
      };
    }
    return { isDue: false, reason: "MONTH_DAY_DOES_NOT_MATCH" };
  }

  // 5. Custom Weekdays (e.g. 'Custom: Mon, Wed, Fri')
  if (cleanRepeat.indexOf("custom") !== -1 || matchesCustomRepeatWeekday(cleanRepeat, nowWeekdayShort)) {
    if (matchesCustomRepeatWeekday(cleanRepeat, nowWeekdayShort)) {
      return {
        isDue: true,
        occurrenceDateStr: todayDateStr,
        scheduledTimeStr: pad(rHour) + ":" + pad(rMin)
      };
    }
    return { isDue: false, reason: "CUSTOM_WEEKDAY_DOES_NOT_MATCH" };
  }

  return { isDue: false, reason: "UNSUPPORTED_REPEAT" };
}

/**
 * Sends a push notification to a specific user via OneSignal REST API.
 * Uses external_id targeting to ensure strictly the authenticated UserID receives it.
 * Never broadcasts or falls back to all users.
 */
function sendOneSignalPushToUser(userId, title, message, dataPayload) {
  var scriptProps = PropertiesService.getScriptProperties();
  var appId = (scriptProps.getProperty("ONESIGNAL_APP_ID") || DEFAULT_ONESIGNAL_APP_ID || "").trim();
  var apiKey = (scriptProps.getProperty("ONESIGNAL_REST_API_KEY") || "").trim();

  if (!apiKey) {
    Logger.log("[ONESIGNAL] ERROR: ONESIGNAL_REST_API_KEY is not configured in Script Properties.");
    return {
      success: false,
      error: "MISSING_REST_API_KEY",
      message: "Please configure ONESIGNAL_REST_API_KEY in Project Settings -> Script Properties."
    };
  }

  if (!userId || userId.trim() === "" || userId.indexOf("@") !== -1) {
    Logger.log("[ONESIGNAL] ERROR: Invalid or missing UserID: " + userId + ". Refusing to send push without valid External ID.");
    return {
      success: false,
      error: "INVALID_USER_ID",
      message: "Push notification requires a valid database UserID (not email)."
    };
  }

  var url = "https://onesignal.com/api/v1/notifications";
  var payload = {
    app_id: appId,
    include_aliases: {
      external_id: [userId.trim()]
    },
    target_channel: "push",
    headings: {
      en: title || "Reminder Alert"
    },
    contents: {
      en: message || "You have a scheduled reminder."
    },
    data: dataPayload || {}
  };

  var options = {
    method: "post",
    contentType: "application/json; charset=utf-8",
    headers: {
      "Authorization": "Basic " + apiKey
    },
    payload: JSON.stringify(payload),
    muteHttpExceptions: true
  };

  try {
    var response = UrlFetchApp.fetch(url, options);
    var statusCode = response.getResponseCode();
    var responseText = response.getContentText();
    var responseJson = {};

    try {
      responseJson = JSON.parse(responseText);
    } catch (_) {}

    if (statusCode >= 200 && statusCode < 300) {
      if (responseJson.errors && responseJson.errors.length > 0) {
        Logger.log("[ONESIGNAL] Push rejected by API: " + JSON.stringify(responseJson.errors));
        return {
          success: false,
          error: "API_REJECTED",
          details: JSON.stringify(responseJson.errors)
        };
      }

      var notificationId = responseJson.id || "";
      var recipients = responseJson.recipients || 0;
      Logger.log("[ONESIGNAL] Push accepted for UserID '" + userId + "' (Notification ID: " + notificationId + ", Recipients: " + recipients + ")");

      return {
        success: true,
        notificationId: notificationId,
        recipients: recipients
      };
    } else {
      Logger.log("[ONESIGNAL] HTTP " + statusCode + " error: " + responseText);
      return {
        success: false,
        error: "HTTP_" + statusCode,
        details: responseText
      };
    }
  } catch (netErr) {
    Logger.log("[ONESIGNAL] Network exception: " + netErr.toString());
    return {
      success: false,
      error: "NETWORK_EXCEPTION",
      details: netErr.toString()
    };
  }
}

/**
 * Internal processor for scheduled reminder notifications with lock protection
 * and duplicate check against NotificationLog sheet.
 */
function processScheduledReminderNotificationsInternal(options) {
  var isDryRun = (options && options.dryRun === true);
  var ss = getSpreadsheet();
  var remindersSheet = ss.getSheetByName(REMINDERS_SHEET);
  if (!remindersSheet) {
    return { success: false, message: "Reminders sheet not found" };
  }

  var lastRow = remindersSheet.getLastRow();
  if (lastRow <= 1) {
    return { success: true, message: "No reminders found", sentCount: 0 };
  }

  var logSheet = getNotificationLogSheet();
  var logLastRow = logSheet.getLastRow();
  var sentKeys = {};

  // Build lookup of already processed occurrence keys from NotificationLog
  if (logLastRow > 1) {
    var logData = logSheet.getRange(2, 4, logLastRow - 1, 3).getValues();
    for (var k = 0; k < logData.length; k++) {
      var key = (logData[k][0] || "").toString().trim();
      var status = (logData[k][2] || "").toString().trim().toUpperCase();
      if (key && (status === "SENT" || status === "ATTEMPTING")) {
        sentKeys[key] = true;
      }
    }
  }

  var now = new Date();
  var nowIst = {
    year: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "yyyy"), 10),
    month: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "MM"), 10),
    day: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "dd"), 10),
    hour: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "HH"), 10),
    minute: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "mm"), 10),
    weekdayShort: Utilities.formatDate(now, DEFAULT_TIMEZONE, "EEE").toUpperCase(),
    weekdayInt: parseInt(Utilities.formatDate(now, DEFAULT_TIMEZONE, "u"), 10)
  };

  var rawValues = remindersSheet.getRange(2, 1, lastRow - 1, 12).getValues();
  var displayValues = remindersSheet.getRange(2, 1, lastRow - 1, 12).getDisplayValues();

  var dueReminders = [];
  var sentCount = 0;
  var skippedCount = 0;

  for (var i = 0; i < rawValues.length; i++) {
    var rRow = rawValues[i];
    var dRow = displayValues[i];

    var reminderId = (rRow[0] || "").toString().trim();
    var userId = (rRow[1] || "").toString().trim();
    var title = (rRow[2] || "").toString().trim();
    var description = (rRow[3] || "").toString().trim();
    var category = (rRow[6] || "Personal").toString().trim();
    var priority = (rRow[7] || "Medium").toString().trim();
    var repeat = (dRow[8] || rRow[8] || "None").toString().trim();
    var status = (dRow[9] || rRow[9] || "Pending").toString().trim();

    // Skip completed or inactive reminders
    var isCompleted = (status.toLowerCase() === "completed" || status.toLowerCase() === "done");
    if (isCompleted || !reminderId || !userId) {
      continue;
    }

    var parsedDt = parseReminderDateTimeIST(rRow[4], rRow[5], dRow[4], dRow[5]);
    var evalResult = evaluateReminderDue(parsedDt, repeat, nowIst);

    if (evalResult.isDue) {
      var occurrenceKey = reminderId + "_" + evalResult.occurrenceDateStr;

      // Duplicate prevention: check if this occurrence has already been dispatched
      if (sentKeys[occurrenceKey]) {
        skippedCount++;
        continue;
      }

      dueReminders.push({
        reminderId: reminderId,
        userId: userId,
        title: title,
        description: description,
        category: category,
        priority: priority,
        repeat: repeat,
        occurrenceKey: occurrenceKey,
        scheduledTime: evalResult.scheduledTimeStr
      });
    }
  }

  Logger.log("[SCHEDULER] Found " + dueReminders.length + " due reminder occurrences (DryRun=" + isDryRun + ")");

  for (var j = 0; j < dueReminders.length; j++) {
    var item = dueReminders[j];
    var notifId = "NOTIF-" + new Date().getTime() + "-" + j;
    var attemptTimestamp = new Date().toISOString();

    if (isDryRun) {
      Logger.log("[DRY-RUN] Would send push to UserID '" + item.userId + "' for Reminder '" + item.title + "' (Key: " + item.occurrenceKey + ")");
      sentCount++;
      continue;
    }

    // Log ATTEMPTING state first to guard against concurrent runs
    logSheet.appendRow([
      notifId,
      item.reminderId,
      item.userId,
      item.occurrenceKey,
      attemptTimestamp,
      "ATTEMPTING",
      "Dispatching OneSignal notification",
      ""
    ]);
    var logEntryRow = logSheet.getLastRow();

    // Dispatch push via OneSignal REST API
    var pushResult = sendOneSignalPushToUser(
      item.userId,
      item.title,
      item.description || (item.category === "Medicine" ? "Time to take your scheduled medication." : "Scheduled reminder alert."),
      {
        reminderId: item.reminderId,
        category: item.category,
        priority: item.priority
      }
    );

    if (pushResult.success) {
      logSheet.getRange(logEntryRow, 6).setValue("SENT");
      logSheet.getRange(logEntryRow, 7).setValue("Accepted by OneSignal");
      logSheet.getRange(logEntryRow, 8).setValue(pushResult.notificationId || "");
      sentKeys[item.occurrenceKey] = true;
      sentCount++;
    } else {
      logSheet.getRange(logEntryRow, 6).setValue("FAILED");
      logSheet.getRange(logEntryRow, 7).setValue(pushResult.error + ": " + (pushResult.details || pushResult.message || ""));
    }
  }

  return {
    success: true,
    dueCount: dueReminders.length,
    sentCount: sentCount,
    skippedCount: skippedCount,
    dryRun: isDryRun
  };
}

/**
 * Main scheduled trigger execution entrypoint.
 * Protected by LockService to guarantee no overlapping concurrent runs.
 */
function processScheduledReminderNotifications() {
  var lock = LockService.getScriptLock();
  try {
    // Wait up to 15 seconds to acquire lock
    lock.waitLock(15000);
    var result = processScheduledReminderNotificationsInternal({ dryRun: false });
    Logger.log("[SCHEDULER RUN COMPLETE] " + JSON.stringify(result));
    return result;
  } catch (err) {
    Logger.log("[SCHEDULER RUN ERROR] " + err.toString());
    return { success: false, error: err.toString() };
  } finally {
    lock.releaseLock();
  }
}

/**
 * Safe test runner to test notification evaluation without sending real pushes unless requested.
 * Run from Apps Script editor: Select 'testScheduledNotificationExecution' and click 'Run'.
 */
function testScheduledNotificationExecution(dryRun) {
  if (dryRun === undefined) dryRun = true;
  Logger.log("=== RUNNING TEST SCHEDULED NOTIFICATION EXECUTION (dryRun=" + dryRun + ") ===");
  var result = processScheduledReminderNotificationsInternal({ dryRun: dryRun });
  Logger.log("Result: " + JSON.stringify(result));
  return result;
}

/**
 * Trigger Setup Function
 * Installs a 5-minute time-driven trigger for processScheduledReminderNotifications.
 * Prevents creating duplicate triggers if already installed.
 * 
 * Run from Apps Script editor: Select 'setupReminderNotificationTrigger' and click 'Run'.
 */
function setupReminderNotificationTrigger() {
  var functionName = "processScheduledReminderNotifications";
  var triggers = ScriptApp.getProjectTriggers();
  for (var i = 0; i < triggers.length; i++) {
    if (triggers[i].getHandlerFunction() === functionName) {
      var msg = "Trigger already installed for " + functionName + " (Trigger ID: " + triggers[i].getUniqueId() + ")";
      Logger.log(msg);
      return msg;
    }
  }

  var newTrigger = ScriptApp.newTrigger(functionName)
    .timeBased()
    .everyMinutes(5)
    .create();

  var successMsg = "Successfully created 5-minute time-driven trigger (Trigger ID: " + newTrigger.getUniqueId() + ")";
  Logger.log(successMsg);
  return successMsg;
}

/**
 * Trigger Teardown Function
 * Removes any existing triggers for processScheduledReminderNotifications.
 */
function removeReminderNotificationTrigger() {
  var functionName = "processScheduledReminderNotifications";
  var triggers = ScriptApp.getProjectTriggers();
  var count = 0;
  for (var i = 0; i < triggers.length; i++) {
    if (triggers[i].getHandlerFunction() === functionName) {
      ScriptApp.deleteTrigger(triggers[i]);
      count++;
    }
  }
  var msg = "Removed " + count + " trigger(s) for " + functionName;
  Logger.log(msg);
  return msg;
}
