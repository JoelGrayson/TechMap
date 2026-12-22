// Deletes every user's checkmarks from production
require('./firestore').deleteCollection('checkmarks');
