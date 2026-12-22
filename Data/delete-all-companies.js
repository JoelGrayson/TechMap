// Deletes every company from production. To remove only some, take them out of all-companies.json and use 2-upload-to-firestore.js.
require('./firestore').deleteCollection('companies');
