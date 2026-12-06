const admin = require('firebase-admin');

// Initialize Firebase Admin
const serviceAccount = require('./functions/service-account-key.json');
admin.initializeApp({
  credential: admin.credential.cert(serviceAccount)
});

const db = admin.firestore();

async function checkUserData() {
  const userId = '98ziMzBOZqRQYIcJS9nlQaJqu9m1';
  
  console.log('🔍 Checking user data for:', userId);
  
  try {
    // Check cachedRuns collection
    console.log('\n📁 Checking cachedRuns...');
    const cachedRunsRef = db.collection('users').doc(userId).collection('cachedRuns');
    const cachedRunsSnapshot = await cachedRunsRef.orderBy('date', 'desc').limit(10).get();
    
    cachedRunsSnapshot.forEach(doc => {
      const data = doc.data();
      const date = data.date.toDate ? data.date.toDate() : data.date;
      const spotifyCount = data.spotifyTracks ? data.spotifyTracks.length : 0;
      console.log(`  📅 ${date.toLocaleDateString()} - ${data.name} - ${spotifyCount} Spotify tracks`);
      
      // Check if this is the 10/26 run
      if (date.toLocaleDateString() === '10/26/2024') {
        console.log(`    🎵 Spotify tracks for 10/26 run:`, data.spotifyTracks?.map(t => t.name) || 'None');
      }
    });
    
    // Check activities collection
    console.log('\n📁 Checking activities...');
    const activitiesRef = db.collection('users').doc(userId).collection('activities');
    const activitiesSnapshot = await activitiesRef.orderBy('date', 'desc').limit(10).get();
    
    activitiesSnapshot.forEach(doc => {
      const data = doc.data();
      const date = data.date.toDate ? data.date.toDate() : data.date;
      const spotifyCount = data.spotifyTracks ? data.spotifyTracks.length : 0;
      console.log(`  📅 ${date.toLocaleDateString()} - ${data.name} - ${spotifyCount} Spotify tracks`);
      
      // Check if this is the 10/26 run
      if (date.toLocaleDateString() === '10/26/2024') {
        console.log(`    🎵 Spotify tracks for 10/26 run:`, data.spotifyTracks?.map(t => t.name) || 'None');
      }
    });
    
    // Check Spotify tokens
    console.log('\n🔑 Checking Spotify tokens...');
    const tokensRef = db.collection('users').doc(userId).collection('tokens').doc('spotify');
    const tokensDoc = await tokensRef.get();
    
    if (tokensDoc.exists) {
      const tokens = tokensDoc.data();
      console.log(`  ✅ Spotify tokens exist - hasRefreshToken: ${!!tokens.refresh_token}`);
      console.log(`  📅 Last updated: ${tokens.lastUpdated?.toDate?.() || tokens.lastUpdated || 'Unknown'}`);
    } else {
      console.log(`  ❌ No Spotify tokens found`);
    }
    
    // Check recent spotify listening history
    console.log('\n🎵 Checking recent Spotify listening history...');
    const spotifyHistoryRef = db.collection('spotifyListeningHistory');
    const recentHistory = await spotifyHistoryRef
      .where('userId', '==', userId)
      .orderBy('playedAt', 'desc')
      .limit(20)
      .get();
    
    console.log(`  📊 Found ${recentHistory.size} recent tracks in global history`);
    
    recentHistory.forEach(doc => {
      const data = doc.data();
      const playedAt = data.playedAt.toDate ? data.playedAt.toDate() : data.playedAt;
      console.log(`    🎵 ${playedAt.toLocaleDateString()} ${playedAt.toLocaleTimeString()} - ${data.trackName} by ${data.artistName}`);
    });
    
  } catch (error) {
    console.error('❌ Error checking user data:', error);
  }
  
  process.exit(0);
}

checkUserData();