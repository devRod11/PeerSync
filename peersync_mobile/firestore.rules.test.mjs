
import { readFileSync } from "node:fs";
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from "@firebase/rules-unit-testing";

import {
  doc,
  getDoc,
  setDoc,
  getDocs,
  collection,
} from "firebase/firestore";

const PROJECT_ID = "peersync-11326";

const testEnv = await initializeTestEnvironment({
  projectId: PROJECT_ID,
  firestore: {
    rules: readFileSync("firestore.rules", "utf8"),
    host: "127.0.0.1",
    port: 8080,
  },
});

let passed = 0;

async function test(name, callback) {
  try {
    await callback();
    passed++;
    console.log(`PASS: ${name}`);
  } catch (error) {
    console.error(`FAIL: ${name}`);
    console.error(error);
    throw error;
  }
}

try {
  // Seed test documents without applying security rules.
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "users/student-1"), {
      displayName: "Test Student",
      role: "student",
      isActive: true,
    });

    await setDoc(doc(db, "users/professor-1"), {
      displayName: "Test Professor",
      role: "professor",
      isActive: true,
    });

    await setDoc(doc(db, "projects/test-project"), {
      title: "Test Project",
    });

    await setDoc(doc(db, "notifications/test-notification"), {
      recipientID: "student-1",
      isRead: false,
    });
  });

  const studentDb = testEnv
    .authenticatedContext("student-1")
    .firestore();

  const professorDb = testEnv
    .authenticatedContext("professor-1")
    .firestore();

  const anotherStudentDb = testEnv
    .authenticatedContext("student-2")
    .firestore();

  const unauthenticatedDb = testEnv.unauthenticatedContext()
    .firestore();

  // 1. Unauthenticated users cannot read profiles.
  await test("Unauthenticated profile read is denied", async () => {
    await assertFails(
      getDoc(doc(unauthenticatedDb, "users/student-1"))
    );
  });

  // 2. Students can read their own profile.
  await test("Student can read own profile", async () => {
    await assertSucceeds(
      getDoc(doc(studentDb, "users/student-1"))
    );
  });

  // 3. Students cannot read another user's profile.
  await test("Student cannot read another profile", async () => {
    await assertFails(
      getDoc(doc(studentDb, "users/professor-1"))
    );
  });

  // 4. Professors can read their own profile.
  await test("Professor can read own profile", async () => {
    await assertSucceeds(
      getDoc(doc(professorDb, "users/professor-1"))
    );
  });

  // 5. Users cannot modify their own profile.
  await test("Student cannot update own profile", async () => {
    await assertFails(
      setDoc(doc(studentDb, "users/student-1"), {
        displayName: "Modified Name",
      })
    );
  });

  // 6. Users cannot create profiles directly.
  await test("Student cannot create another profile", async () => {
    await assertFails(
      setDoc(doc(studentDb, "users/student-2"), {
        displayName: "Unauthorized User",
      })
    );
  });

  // 7. Users cannot read projects directly.
  await test("Student cannot read projects directly", async () => {
    await assertFails(
      getDoc(doc(studentDb, "projects/test-project"))
    );
  });

  // 8. Users cannot read notifications directly.
  await test("Student cannot read notifications directly", async () => {
    await assertFails(
      getDocs(collection(studentDb, "notifications"))
    );
  });

  // 9. A different authenticated user cannot read another profile.
  await test("Another student cannot read first student's profile", async () => {
    await assertFails(
      getDoc(doc(anotherStudentDb, "users/student-1"))
    );
  });

  console.log(`\n${passed}/9 Firestore security tests passed.`);
} finally {
  await testEnv.cleanup();
}
