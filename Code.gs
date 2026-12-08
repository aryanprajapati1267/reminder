/**
 * Google Apps Script - Multi-User Smart Reminder Backend
 * Web App URL: https://script.google.com/macros/s/AKfycbzalNpjBOBpBiCTve99EY7oDF_v_y8Qa0cnddHwfTJqx6vk2MoqIBGy--4d831XUmJHFQ/exec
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
var NOTIFICATION_LOG_SHEET = "NotificationLog";
var DEFAULT_TIMEZONE = "Asia/Kolkata";
var DEFAULT_ONESIGNAL_APP_ID = "8eaf2597-8ab0-4cc4-9a2b-ac8040d1a021";
var OTP_EXPIRATION_MINUTES = 5;

/**
 * Run this function once from the Apps Script editor to authorize email permissions:
 * Select 'authorizeMailApp' in the function dropdown and click 'Run'.
 */
function authorizeMailApp() {
  MailApp.getRemainingDailyQuota();
  return "MailApp authorization successful";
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
    var computedHash = computeHashWithSalt(entered.trim(), salt);
    if (computedHash.toLowerCase() === expectedHash.toLowerCase()) {
      return true;
    }
  } else if (parts.length === 3 && parts[0].toLowerCase() === "sha256") {
    var salt = parts[1];
    var expectedHash = parts[2];
    var computedHash = computeHashWithSalt(entered.trim(), salt);
    if (computedHash.toLowerCase() === expectedHash.toLowerCase()) {
      return true;
    }
  }

  return false;
}

function computeHashWithSalt(password, salt) {
  var raw = salt + password;
  var digest = Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, raw, Utilities.Charset.UTF_8);
  var hash = "";
  for (var i = 0; i < digest.length; i++) {
    var byteVal = digest[i];
    if (byteVal < 0) byteVal += 256;
    var byteHex = byteVal.toString(16);
    if (byteHex.length === 1) byteHex = "0" + byteHex;
    hash += byteHex;
  }
  return hash;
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
    var sheet = ss.getSheetByName(USERS_SHEET);
    if (!sheet) {
      sheet = ss.insertSheet(USERS_SHEET);
      sheet.appendRow(["id", "name", "email", "password", "createdAt"]);
    }

    var lastRow = sheet.getLastRow();
    if (lastRow > 1) {
      var emailValues = sheet.getRange(2, 3, lastRow - 1, 1).getValues();
      for (var i = 0; i < emailValues.length; i++) {
        if (emailValues[i][0].toString().trim().toLowerCase() === cleanEmail) {
          return jsonResponse({
            success: false,
            message: "Email is already registered"
          });
        }
      }
    }

    // Check OTP verification state if an OTP signup flow was initiated
    var otpSheet = ss.getSheetByName(OTP_SHEET);
    var hasOtpRecord = false;
    var isOtpVerified = false;
    var verifiedOtpRowIndex = -1;

    if (otpSheet && otpSheet.getLastRow() > 1) {
      var otpData = otpSheet.getRange(2, 1, otpSheet.getLastRow() - 1, 7).getValues();
      for (var k = otpData.length - 1; k >= 0; k--) {
        var oEmail = (otpData[k][1] || "").toString().trim().toLowerCase();
        var oPurpose = (otpData[k][3] || "").toString().trim().toLowerCase();
        var oVerified = (otpData[k][5] || "").toString().trim().toUpperCase();

        if (oEmail === cleanEmail && oPurpose === "signup") {
          hasOtpRecord = true;
          if (oVerified === "TRUE") {
            isOtpVerified = true;
            verifiedOtpRowIndex = k + 2;
          }
          break;
        }
      }
    }

    // If an OTP record was generated for signup, it must be verified before user creation
    if (hasOtpRecord && !isOtpVerified) {
      return jsonResponse({
        success: false,
        message: "Email verification required. Please verify OTP first."
      });
    }

    // Consume the verified OTP record so it cannot be reused
    if (isOtpVerified && verifiedOtpRowIndex > 0 && otpSheet) {
      otpSheet.getRange(verifiedOtpRowIndex, 6).setValue("CONSUMED");
    }

    // Generate unique UserID: USR-TIMESTAMP
    var userId = (data.id || data.userId || "").toString().trim();
    if (!userId) {
      userId = "USR-" + new Date().getTime();
    }

    var createdAt = new Date().toISOString();

    // Column mapping: A = id, B = name, C = email, D = password, E = createdAt
    sheet.appendRow([userId, name, email, password, createdAt]);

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
      return jsonResponse({
        success: true,
        message: "Login successful",
        otpRequired: true,
        user: {
          id: (row[cols.id - 1] || "").toString(),
          name: (row[cols.name - 1] || "").toString(),
          email: (row[cols.email - 1] || "").toString()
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
 * GET USER
 * Retrieve user details by UserID (or email as fallback)
 */
function handleGetUser(params) {
  var userId = (params.userId || params.id || "").toString().trim();
  var email = (params.email || "").toString().trim().toLowerCase();

  if (!userId && !email) {
    return jsonResponse({
      success: false,
      message: "userId or email is required"
    });
  }

  var ss = getSpreadsheet();
  var sheet = ss.getSheetByName(USERS_SHEET);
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

  var values = sheet.getRange(2, 1, lastRow - 1, 5).getValues();
  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    var rowId = (row[0] || "").toString().trim();
    var rowEmail = (row[2] || "").toString().trim().toLowerCase();

    var isMatch = false;
    if (userId && rowId === userId) {
      isMatch = true;
    } else if (!userId && email && rowEmail === email) {
      isMatch = true;
    }

    if (isMatch) {
      return jsonResponse({
        success: true,
        user: {
          id: rowId,
          name: (row[1] || "").toString(),
          email: (row[2] || "").toString(),
          createdAt: formatCellString(row[4])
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
 * Uses UserID to identify the user.
 * Verifies that the new email is not already taken by another UserID.
 */
function handleUpdateProfile(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var userId = (data.userId || data.id || "").toString().trim();
    if (!userId) {
      return jsonResponse({
        success: false,
        message: "userId is required to update profile"
      });
    }

    var newName = (data.name !== undefined) ? data.name.toString().trim() : null;
    var newEmail = (data.email !== undefined) ? data.email.toString().trim() : null;

    var ss = getSpreadsheet();
    var sheet = ss.getSheetByName(USERS_SHEET);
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

    var values = sheet.getRange(2, 1, lastRow - 1, 5).getValues();
    var userRowIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var rowId = (values[i][0] || "").toString().trim();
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
          var otherEmail = (values[j][2] || "").toString().trim().toLowerCase();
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
    var finalName = (newName !== null) ? newName : (values[userRowIndex][1] || "").toString();
    var finalEmail = (newEmail !== null) ? newEmail : (values[userRowIndex][2] || "").toString();

    if (newName !== null) {
      sheet.getRange(targetSheetRow, 2).setValue(finalName);
    }
    if (newEmail !== null) {
      sheet.getRange(targetSheetRow, 3).setValue(finalEmail);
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
 * Uses UserID (or email as fallback) to identify the user.
 * Requires: currentPassword and newPassword.
 * Verifies currentPassword before changing.
 */
function handleChangePassword(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var userId = (data.userId || data.id || "").toString().trim();
    var email = (data.email || "").toString().trim().toLowerCase();
    var currentPassword = (data.currentPassword || "").toString();
    var newPassword = (data.newPassword || "").toString();

    if ((!userId && !email) || !currentPassword || !newPassword) {
      return jsonResponse({
        success: false,
        message: "userId (or email), currentPassword, and newPassword are required"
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

    var ss = getSpreadsheet();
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

      var isMatch = false;
      if (userId && rowId === userId) {
        if (email && rowEmail && rowEmail !== email) {
          isMatch = false;
        } else {
          isMatch = true;
        }
      } else if (!userId && email && rowEmail === email) {
        isMatch = true;
      }

      if (isMatch) {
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

    var storedPassword = (values[userRowIndex][cols.password - 1] || "").toString();
    if (!verifyPassword(currentPassword, storedPassword)) {
      return jsonResponse({
        success: false,
        message: "Current password is incorrect"
      });
    }

    var targetSheetRow = userRowIndex + 2;
    sheet.getRange(targetSheetRow, cols.password).setValue(cleanNewPassword);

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
 * Requires: email and newPassword.
 * Strictly verifies that a valid OTP was verified on the server for this email with purpose 'reset'.
 * Consumes the verified OTP so it cannot be reused.
 */
function handleResetPassword(data) {
  var lock = LockService.getScriptLock();
  try {
    lock.waitLock(10000);

    var email = (data.email || "").toString().trim().toLowerCase();
    var newPassword = (data.newPassword || "").toString();

    if (!email || !newPassword) {
      return jsonResponse({
        success: false,
        message: "email and newPassword are required"
      });
    }

    var ss = getSpreadsheet();
    var sheet = ss.getSheetByName(USERS_SHEET);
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

    var values = sheet.getRange(2, 1, lastRow - 1, 5).getValues();
    var userRowIndex = -1;

    for (var i = 0; i < values.length; i++) {
      var rowEmail = (values[i][2] || "").toString().trim().toLowerCase();
      if (rowEmail === email) {
        userRowIndex = i;
        break;
      }
    }

    if (userRowIndex === -1) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    // Verify OTP state in the OTP sheet
    var otpSheet = ss.getSheetByName(OTP_SHEET);
    if (!otpSheet || otpSheet.getLastRow() <= 1) {
      return jsonResponse({
        success: false,
        message: "Password reset requires a verified OTP. Please verify OTP first."
      });
    }

    var otpData = otpSheet.getRange(2, 1, otpSheet.getLastRow() - 1, 7).getValues();
    var nowTime = new Date().getTime();
    var verifiedOtpRowIndex = -1;

    // Search backwards for the newest reset OTP for this email
    for (var k = otpData.length - 1; k >= 0; k--) {
      var oEmail = (otpData[k][1] || "").toString().trim().toLowerCase();
      var oOtp = (otpData[k][2] || "").toString().trim();
      var oPurpose = (otpData[k][3] || "").toString().trim().toLowerCase();
      var oExpiresAt = new Date(otpData[k][4]).getTime();
      var oVerified = (otpData[k][5] || "").toString().trim().toUpperCase();

      if (oEmail === email && (oPurpose === "reset" || oPurpose === "forgotpassword")) {
        // If data.otp is optionally provided, also ensure it matches
        var otpMatch = true;
        if (data.otp && data.otp.toString().trim() !== "") {
          otpMatch = (oOtp === data.otp.toString().trim());
        }

        // Allow reasonable window for completing password entry (within expiry + 10 minute completion window)
        var maxValidTime = Math.max(oExpiresAt, oExpiresAt + (10 * 60 * 1000));
        if (oVerified === "TRUE" && otpMatch && !isNaN(oExpiresAt) && nowTime <= maxValidTime) {
          verifiedOtpRowIndex = k + 2;
          break;
        } else {
          return jsonResponse({
            success: false,
            message: "Password reset requires a verified OTP. Please verify OTP first."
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

    // Update password in Users sheet
    var targetSheetRow = userRowIndex + 2;
    sheet.getRange(targetSheetRow, 4).setValue(newPassword);

    // Consume the verified OTP record so it cannot be used again
    otpSheet.getRange(verifiedOtpRowIndex, 6).setValue("CONSUMED");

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
  var userId = (params.userId || params.UserID || "").toString().trim();

  if (!userId) {
    return jsonResponse({
      success: false,
      message: "userId is required to fetch reminders"
    });
  }

  var ss = getSpreadsheet();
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
  var values = sheet.getRange(2, 1, lastRow - 1, lastCol).getValues();

  var reminders = [];

  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    var rowUserId = (row[1] || "").toString().trim();

    // Strictly filter by UserID
    if (rowUserId === userId) {
      var reminderId = (row[0] || "").toString().trim();
      var title = (row[2] || "").toString();
      var description = (row[3] || "").toString();
      
      var date = formatCellString(row[4]);
      var time = formatCellString(row[5]);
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

    var userId = (data.userId || data.UserID || "").toString().trim();
    if (!userId) {
      return jsonResponse({
        success: false,
        message: "userId is required to add reminder"
      });
    }

    var ss = getSpreadsheet();
    var usersSheet = ss.getSheetByName(USERS_SHEET);
    if (!usersSheet) {
      return jsonResponse({
        success: false,
        message: "Users sheet not found"
      });
    }

    // Verify UserID exists in the Users sheet
    var usersLastRow = usersSheet.getLastRow();
    var userExists = false;

    if (usersLastRow > 1) {
      var userIds = usersSheet.getRange(2, 1, usersLastRow - 1, 1).getValues();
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
    var date = (data.date || data.Date || "").toString().trim();
    var time = (data.time || data.Time || "").toString().trim();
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

    // Append exactly into columns A through L
    remindersSheet.appendRow([
      reminderId,   // A: ReminderID
      userId,       // B: UserID
      title,        // C: Title
      description,  // D: Description
      date,         // E: Date
      time,         // F: Time
      category,     // G: Category
      priority,     // H: Priority
      repeat,       // I: Repeat
      status,       // J: Status
      createdAt,    // K: CreatedAt
      updatedAt     // L: UpdatedAt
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

    var reminderId = (data.id || data.reminderId || data.ReminderID || "").toString().trim();
    var userId = (data.userId || data.UserID || "").toString().trim();

    if (!reminderId || !userId) {
      return jsonResponse({
        success: false,
        message: "Both reminderId and userId are required to update reminder"
      });
    }

    var ss = getSpreadsheet();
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

    var title = (data.title !== undefined) ? data.title : (data.Title !== undefined ? data.Title : (data.fullTitle !== undefined ? data.fullTitle : existingRow[2]));
    var description = (data.description !== undefined) ? data.description : (data.Description !== undefined ? data.Description : (data.fullDescription !== undefined ? data.fullDescription : existingRow[3]));
    var date = (data.date !== undefined) ? data.date : (data.Date !== undefined ? data.Date : existingRow[4]);
    var time = (data.time !== undefined) ? data.time : (data.Time !== undefined ? data.Time : existingRow[5]);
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

    // Update columns C through J (8 columns: C, D, E, F, G, H, I, J)
    sheet.getRange(sheetRowNum, 3, 1, 8).setValues([[
      title,
      description,
      date,
      time,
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

    var reminderId = (data.id || data.reminderId || data.ReminderID || "").toString().trim();
    var userId = (data.userId || data.UserID || "").toString().trim();

    if (!reminderId || !userId) {
      return jsonResponse({
        success: false,
        message: "Both reminderId and userId are required to delete reminder"
      });
    }

    var ss = getSpreadsheet();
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
 */
function getOtpSheet() {
  var ss = getSpreadsheet();
  var sheet = ss.getSheetByName(OTP_SHEET);
  if (!sheet) {
    sheet = ss.insertSheet(OTP_SHEET);
    sheet.appendRow(["id", "email", "otp", "purpose", "expiresAt", "verified", "createdAt"]);
  }
  return sheet;
}

/**
 * Sends an OTP email to the recipient using MailApp.
 * @param {string} email
 * @param {string} otp
 * @param {string} purpose ('signup', 'login', or 'reset')
 */
function sendOtpEmail(email, otp, purpose) {
  var subject = "";
  var cleanPurpose = (purpose || "").toString().trim().toLowerCase();

  if (cleanPurpose === "signup") {
    subject = "Smart Reminder - Signup Verification Code";
  } else if (cleanPurpose === "login") {
    subject = "Smart Reminder - Login Verification Code";
  } else if (cleanPurpose === "reset" || cleanPurpose === "forgotpassword") {
    subject = "Smart Reminder - Password Reset Verification Code";
  } else {
    subject = "Smart Reminder - Verification Code";
  }

  var htmlBody = 
    "<div style='font-family: Arial, sans-serif; max-width: 500px; margin: auto; padding: 20px; border: 1px solid #E5E7EB; border-radius: 12px;'>" +
      "<h2 style='color: #4F46E5; text-align: center; margin-bottom: 24px;'>Smart Reminder</h2>" +
      "<p style='color: #374151; font-size: 16px;'>Hello,</p>" +
      "<p style='color: #374151; font-size: 15px;'>Your verification code is:</p>" +
      "<div style='background-color: #EEF2FF; border: 1px dashed #6366F1; border-radius: 8px; padding: 16px; text-align: center; margin: 24px 0;'>" +
        "<span style='font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #4F46E5;'>" + otp + "</span>" +
      "</div>" +
      "<p style='color: #6B7280; font-size: 14px;'>This code is valid for <strong>5 minutes</strong>. Do not share this code with anyone.</p>" +
      "<hr style='border: none; border-top: 1px solid #E5E7EB; margin: 24px 0;' />" +
      "<p style='color: #9CA3AF; font-size: 12px; text-align: center;'>If you did not request this code, please ignore this email.</p>" +
    "</div>";

  var body = "Your Smart Reminder verification code is: " + otp + "\n\nThis code expires in 5 minutes.";

  MailApp.sendEmail({
    to: email,
    subject: subject,
    body: body,
    htmlBody: htmlBody
  });

  return true;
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
    var usersSheet = ss.getSheetByName(USERS_SHEET);
    if (usersSheet && usersSheet.getLastRow() > 1) {
      var emailValues = usersSheet.getRange(2, 3, usersSheet.getLastRow() - 1, 1).getValues();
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
    otpSheet.appendRow([otpId, email, "'" + otp, "signup", expiresAt, "FALSE", createdAt]);

    sendOtpEmail(email, otp, "signup");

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
    var usersSheet = ss.getSheetByName(USERS_SHEET);
    if (!usersSheet || usersSheet.getLastRow() <= 1) {
      return jsonResponse({
        success: false,
        message: "User not found"
      });
    }

    var emailValues = usersSheet.getRange(2, 3, usersSheet.getLastRow() - 1, 1).getValues();
    var userExists = false;
    for (var i = 0; i < emailValues.length; i++) {
      if ((emailValues[i][0] || "").toString().trim().toLowerCase() === email) {
        userExists = true;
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
    otpSheet.appendRow([otpId, email, "'" + otp, "login", expiresAt, "FALSE", createdAt]);

    sendOtpEmail(email, otp, "login");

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
    var usersSheet = ss.getSheetByName(USERS_SHEET);
    if (!usersSheet || usersSheet.getLastRow() <= 1) {
      return jsonResponse({
        success: false,
        message: "Email is not registered"
      });
    }

    var emailValues = usersSheet.getRange(2, 3, usersSheet.getLastRow() - 1, 1).getValues();
    var userExists = false;
    for (var i = 0; i < emailValues.length; i++) {
      if ((emailValues[i][0] || "").toString().trim().toLowerCase() === email) {
        userExists = true;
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
    otpSheet.appendRow([otpId, email, "'" + otp, "reset", expiresAt, "FALSE", createdAt]);

    sendOtpEmail(email, otp, "reset");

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

    // Mark verified = TRUE
    sheet.getRange(matchedRowIndex, 6).setValue("TRUE");

    return jsonResponse({
      success: true,
      message: "OTP verified successfully"
    });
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
