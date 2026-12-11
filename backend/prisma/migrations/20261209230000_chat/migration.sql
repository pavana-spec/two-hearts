-- Chat between matched members; men unlock chat once per person with coins
CREATE TABLE "Message" (
    "id" TEXT NOT NULL,
    "fromUserId" TEXT NOT NULL,
    "toUserId" TEXT NOT NULL,
    "text" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "readAt" TIMESTAMP(3),
    CONSTRAINT "Message_pkey" PRIMARY KEY ("id")
);
CREATE INDEX "Message_fromUserId_toUserId_createdAt_idx" ON "Message"("fromUserId", "toUserId", "createdAt");
CREATE INDEX "Message_toUserId_readAt_idx" ON "Message"("toUserId", "readAt");

CREATE TABLE "ChatUnlock" (
    "id" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "targetUserId" TEXT NOT NULL,
    "coins" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "ChatUnlock_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "ChatUnlock_userId_targetUserId_key" ON "ChatUnlock"("userId", "targetUserId");
