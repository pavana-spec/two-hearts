-- Paid perks: Premium, daily coins, super likes, gifts, see who liked you, top picks
ALTER TABLE "User" ADD COLUMN "premiumUntil" TIMESTAMP(3);
ALTER TABLE "User" ADD COLUMN "lastDailyBonusAt" TIMESTAMP(3);
ALTER TABLE "Interest" ADD COLUMN "superLike" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "Message" ADD COLUMN "gift" TEXT;

CREATE TABLE "LikeReveal" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "targetUserId" TEXT NOT NULL,
    "coins" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "LikeReveal_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "LikeReveal_userId_targetUserId_key" ON "LikeReveal"("userId", "targetUserId");

CREATE TABLE "TopPicksUnlock" (
    "userId" TEXT NOT NULL,
    "day" TEXT NOT NULL,
    "coins" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "TopPicksUnlock_pkey" PRIMARY KEY ("userId", "day")
);

CREATE TABLE "CoinSpend" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "kind" TEXT NOT NULL,
    "coins" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "CoinSpend_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "CoinSpend_userId_kind_createdAt_idx" ON "CoinSpend"("userId", "kind", "createdAt");
