const functions = require("firebase-functions/v1");
const admin = require("firebase-admin");

admin.initializeApp();

exports.joinHouseholdByInviteCode = functions.https.onCall(async (data, context) =>
{
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const { inviteCode } = data || {};
  if (!inviteCode || typeof inviteCode !== "string") {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "The function must be called with a string argument \"inviteCode\"."
    );
  }

  const firestore = admin.firestore();
  const households = firestore.collection("households");

  const query = await households.where("inviteCode", "==", inviteCode).limit(1).get();

  if (query.empty) {
    throw new functions.https.HttpsError("not-found", "No household found for that invite code.");
  }

  const householdDoc = query.docs[0];
  const householdId = householdDoc.id;
  const uid = context.auth.uid;

  try {
    await firestore.runTransaction(async (transaction) => {
      const householdRef = households.doc(householdId);
      const userRef = firestore.collection("users").doc(uid);

      const householdSnapshot = await transaction.get(householdRef);
      if (!householdSnapshot.exists) {
        throw new functions.https.HttpsError("not-found", "Household does not exist.");
      }

      const householdData = householdSnapshot.data() || {};
      if (householdData.inviteCode !== inviteCode) {
        throw new functions.https.HttpsError("not-found", "Invite code is no longer valid.");
      }

      const expiresAt = householdData.inviteCodeExpiresAt;
      if (expiresAt && typeof expiresAt.toMillis === "function" && expiresAt.toMillis() <= Date.now()) {
        throw new functions.https.HttpsError("failed-precondition", "Invite code has expired.");
      }

      const userSnapshot = await transaction.get(userRef);
      const previousHouseholdId = userSnapshot.exists ? userSnapshot.data()?.householdId : null;
      let prevHouseholdRef = null;
      let prevHouseholdExists = false;
      if (typeof previousHouseholdId === "string" && previousHouseholdId && previousHouseholdId !== householdId) {
        prevHouseholdRef = households.doc(previousHouseholdId);
        const prevSnap = await transaction.get(prevHouseholdRef);
        prevHouseholdExists = prevSnap.exists;
      }

      const members = Array.isArray(householdData.members) ? householdData.members : [];
      if (prevHouseholdRef && prevHouseholdExists) {
        transaction.update(prevHouseholdRef, {
          members: admin.firestore.FieldValue.arrayRemove(uid),
        });
      }
      if (!members.includes(uid)) {
        transaction.update(householdRef, {
          members: admin.firestore.FieldValue.arrayUnion(uid),
        });
      }
      transaction.set(userRef, { householdId }, { merge: true });
    });

    return { householdId };
  } catch (error) {
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    console.error("Transaction failed:", error);
    throw new functions.https.HttpsError("internal", "Failed to join household.");
  }
});

exports.deleteUserAccount = functions.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const uid = context.auth.uid;
  const firestore = admin.firestore();

  try {
    const memberHouseholds = await firestore
      .collection("households")
      .where("members", "array-contains", uid)
      .get();

    const batch = firestore.batch();
    for (const doc of memberHouseholds.docs) {
      batch.update(doc.ref, {
        members: admin.firestore.FieldValue.arrayRemove(uid),
      });
    }
    await batch.commit();

    // Recursively delete users/{uid} and any nested subcollections (e.g., groceries, tasks).
    await firestore.recursiveDelete(firestore.collection("users").doc(uid));

    try {
      await admin.storage().bucket().file(`users/${uid}/profile.jpg`).delete();
    } catch (storageErr) {
      if (storageErr?.code !== 404) {
        console.warn("Best-effort avatar delete failed:", storageErr);
      }
    }

    await admin.auth().deleteUser(uid);
    return { deleted: true };
  } catch (error) {
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    console.error("Account deletion failed:", error);
    throw new functions.https.HttpsError("internal", "Failed to delete account.");
  }
});

const { onDocumentWritten } = require("firebase-functions/v2/firestore");

exports.onGroceryListUpdate = onDocumentWritten(
  "households/{householdId}/groceries/{groceryId}",
  async (event) =>
  {
    const { householdId, groceryId } = event.params;
    const beforeExists = Boolean(event.data?.before?.exists);
    const afterExists = Boolean(event.data?.after?.exists);
    const operation = !beforeExists && afterExists
      ? "create"
      : beforeExists && !afterExists
        ? "delete"
        : "update";
    const updatedAt = String(Date.now());

    const payload = {
      data: {
        action: "update_shopping_list",
        type: "shopping_update",
        householdId: String(householdId),
        groceryId: String(groceryId),
        operation,
        updatedAt,
      },
      android: {
        collapseKey: `shopping_${householdId}`,
      },
      apns: {
        headers: {
          "apns-priority": "5",
          "apns-collapse-id": `shopping_${householdId}`,
        },
        payload: {
          aps: {
            "content-available": 1,
          },
        },
      },
      topic: `household_${householdId}`
    };

    try {
      await admin.messaging().send(payload);
      console.log(
        `Sent silent push to topic: household_${householdId} (groceryId=${groceryId}, op=${operation})`
      );
    } catch (error) {
      console.error("Failed to send silent push for shopping update: ", error);
    }
  }
);

