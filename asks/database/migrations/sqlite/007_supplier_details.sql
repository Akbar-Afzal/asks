-- Version 7: more about each supplier (all optional, NULL when blank).
ALTER TABLE supplier ADD COLUMN company TEXT;
ALTER TABLE supplier ADD COLUMN contact_person TEXT;
ALTER TABLE supplier ADD COLUMN email TEXT;
ALTER TABLE supplier ADD COLUMN address TEXT;
ALTER TABLE supplier ADD COLUMN supplies TEXT;
ALTER TABLE supplier ADD COLUMN notes TEXT;
