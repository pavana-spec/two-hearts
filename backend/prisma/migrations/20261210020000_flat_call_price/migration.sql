-- Calls cost a flat price per call (unlimited time)
ALTER TABLE "Call" ADD COLUMN "price" INTEGER NOT NULL DEFAULT 0;
