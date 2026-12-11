// Adds sample approved profiles so the app has something to show while testing.
// Run: npm run db:seed
import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const samples = [
  ['+911000000001', 'Priya Raman', 'FEMALE', '1997-04-12', 'Iyer', 'Software Engineer', 'B.E. Computer Science', 'Chennai', 'Tamil Nadu', 160, 'Father is a retired bank manager, mother is a teacher. One younger brother studying engineering.'],
  ['+911000000002', 'Arun Kumar', 'MALE', '1994-09-03', 'Mudaliar', 'Doctor', 'MBBS, MD', 'Coimbatore', 'Tamil Nadu', 175, 'Joint family. Father runs a textile business, mother is a homemaker. Elder sister is married.'],
  ['+911000000003', 'Divya Shankar', 'FEMALE', '1998-01-25', 'Pillai', 'Teacher', 'M.A., B.Ed.', 'Madurai', 'Tamil Nadu', 158, 'Nuclear family. Father is a government officer, mother is a homemaker.'],
  ['+911000000004', 'Karthik Subramanian', 'MALE', '1993-06-18', 'Iyer', 'Software Engineer', 'M.Tech', 'Bengaluru', 'Karnataka', 178, 'Parents are both retired professors. One younger sister working in Pune.'],
  ['+911000000005', 'Meena Lakshmi', 'FEMALE', '1996-11-30', 'Chettiar', 'Chartered Accountant', 'B.Com, CA', 'Thanjavur', 'Tamil Nadu', 162, 'Family runs a jewellery business. Two elder brothers, both married.'],
  ['+911000000006', 'Vignesh Rajan', 'MALE', '1995-02-08', 'Nadar', 'Business Owner', 'MBA', 'Tirunelveli', 'Tamil Nadu', 172, 'Father owns a hardware store, mother is a homemaker. Only son.'],
];

// Interests and vibe answers per sample, so vibe matches give varied results
const V = (lookingFor, weekend, personality, talk, loveLanguage, sleep, food, drinks) =>
  ({ lookingFor, weekend, personality, talk, loveLanguage, sleep, food, drinks });
const vibes = {
  '+911000000001': [['Music', 'Travel', 'Reading', 'Coffee', 'Yoga'], V('Marriage', 'Travel & adventure', 'Ambivert', 'Long calls', 'Quality time', 'Night owl', 'Vegetarian', 'Never')],
  '+911000000002': [['Music', 'Travel', 'Cricket', 'Coffee', 'Photography'], V('Marriage', 'Travel & adventure', 'Ambivert', 'Long calls', 'Quality time', 'Night owl', 'Vegetarian', 'Socially')],
  '+911000000003': [['Reading', 'Art', 'Cooking', 'Spirituality'], V('Marriage', 'Family time', 'Introvert', 'Meeting in person', 'Helping out', 'Early bird', 'Vegetarian', 'Never')],
  '+911000000004': [['Tech', 'Startups', 'Trekking', 'Gaming', 'Coffee'], V('Serious relationship', 'Travel & adventure', 'Introvert', 'Texting all day', 'Quality time', 'Night owl', 'Eggetarian', 'Socially')],
  '+911000000005': [['Fashion', 'Shopping', 'Dancing', 'Movies', 'Foodie'], V('Friendship first', 'Party with friends', 'Extrovert', 'Video calls', 'Gifts', 'Night owl', 'Non-vegetarian', 'Socially')],
  '+911000000006': [['Bikes & cars', 'Cricket', 'Movies', 'Foodie', 'Fitness'], V('Serious relationship', 'Party with friends', 'Extrovert', 'Meeting in person', 'Hugs & touch', 'Early bird', 'Non-vegetarian', 'Regularly')],
};

for (const [phone, fullName, gender, dob, caste, occupation, education, city, state, heightCm, familyDescription] of samples) {
  await prisma.user.upsert({
    where: { phone },
    update: {},
    create: {
      phone,
      status: 'APPROVED',
      profile: {
        create: {
          fullName,
          gender,
          dateOfBirth: new Date(`${dob}T00:00:00Z`),
          caste,
          occupation,
          education,
          city,
          state,
          heightCm,
          familyDescription,
        },
      },
    },
  });
  // Fill in interests and vibe for sample profiles that do not have them yet
  const [interests, vibe] = vibes[phone];
  await prisma.profile.updateMany({
    where: { user: { phone }, interests: { isEmpty: true } },
    data: { interests, vibe },
  });
  // Lifestyle answers for samples that do not have them yet (varied by sample)
  const n = samples.findIndex((x) => x[0] === phone);
  const pick = (list) => list[n % list.length];
  const prof = await prisma.profile.findFirst({ where: { user: { phone } } });
  if (prof?.vibe && !prof.vibe.bodyType) {
    await prisma.profile.update({
      where: { id: prof.id },
      data: {
        vibe: {
          ...prof.vibe,
          bodyType: pick(['Slim', 'Fit / athletic', 'Average', 'Chubby / curvy', 'Slim']),
          style: pick(['Traditional', 'Posh & classy', 'Modern & trendy', 'Simple & casual']),
          smoking: pick(['Never', 'Never', 'Sometimes']),
          partying: pick(['Rarely', 'Sometimes', 'Every weekend']),
        },
      },
    });
  }
}
console.log(`Seeded ${samples.length} sample profiles.`);
await prisma.$disconnect();
