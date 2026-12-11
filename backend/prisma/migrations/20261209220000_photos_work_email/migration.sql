-- Photo gallery, pictures stored in the database, company email confirmation
ALTER TABLE "User" ADD COLUMN "workEmail" TEXT;
ALTER TABLE "User" ADD COLUMN "workEmailVerifiedAt" TIMESTAMP(3);
ALTER TABLE "Profile" ADD COLUMN "photos" TEXT[] DEFAULT ARRAY[]::TEXT[];

CREATE TABLE "Image" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "mime" TEXT NOT NULL,
    "data" BYTEA NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "Image_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "Image_userId_idx" ON "Image"("userId");

CREATE TABLE "WorkEmailCode" (
    "userId" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "codeHash" TEXT NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "expiresAt" TIMESTAMP(3) NOT NULL,
    "sentAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "WorkEmailCode_pkey" PRIMARY KEY ("userId")
);
