-- Sign-in moves from Google / Firebase phone tokens to passwords held here.
-- Only BCrypt hashes are stored; the plaintext never reaches the database.
-- Nullable so the migration applies to any existing rows; the application
-- requires a hash for every account it creates, and a row without one simply
-- cannot sign in.
ALTER TABLE students ADD COLUMN password_hash VARCHAR(100) NULL;
ALTER TABLE drivers  ADD COLUMN password_hash VARCHAR(100) NULL;

-- The Firebase subject is meaningless without Firebase.
ALTER TABLE drivers DROP COLUMN firebase_uid;
