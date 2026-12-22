const { initializeApp, cert }=require('firebase-admin/app');
const { getFirestore }=require('firebase-admin/firestore');

initializeApp({
    credential: cert(require('../Private/joelgrayson-techmap.json'))
});

const db=getFirestore(); //use the (default) firebase database because this is what @FirestoreQuery works with

const MAX_BATCH_SIZE=500;

/** Commits in batches because Firestore limits how many writes fit in one
 * @param {((batch: FirebaseFirestore.WriteBatch)=>void)[]} writes */
async function commitInBatches(writes) {
    for (let i=0; i<writes.length; i+=MAX_BATCH_SIZE) {
        const batch=db.batch();
        writes.slice(i, i+MAX_BATCH_SIZE).forEach(write=>write(batch));
        await batch.commit();
    }
}

/** Deletes every document in a collection, but only when run with --yes */
async function deleteCollection(name) {
    const snapshot=await db.collection(name).get();
    if (!process.argv.includes('--yes')) {
        console.log(`This would delete all ${snapshot.size} documents in ${name} from production. Run again with --yes to delete them.`);
        return;
    }
    await commitInBatches(snapshot.docs.map(doc=>batch=>batch.delete(doc.ref)));
    console.log(`Deleted ${snapshot.size} documents from ${name}.`);
}

module.exports={ db, commitInBatches, deleteCollection };
