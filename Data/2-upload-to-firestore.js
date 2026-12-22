// Makes the companies in Firestore match all-companies.json.
//   node 2-upload-to-firestore.js                            shows what would change
//   node 2-upload-to-firestore.js --apply                    adds and updates companies
//   node 2-upload-to-firestore.js --apply --delete-removed   also deletes those no longer in all-companies.json

const { FIELD_TYPES, readCompanies, validate }=require('./companies');
const { db, commitInBatches }=require('./firestore');

const apply=process.argv.includes('--apply');
const deleteRemoved=process.argv.includes('--delete-removed');
const FIELDS=Object.keys(FIELD_TYPES).filter(field=>field!=='id'); //the id is the document's name

async function main() {
    const companies=readCompanies();
    const problems=validate(companies);
    if (problems.length) {
        problems.forEach(problem=>console.error(problem));
        throw new Error('Fix the problems in all-companies.json before uploading');
    }

    const collection=db.collection('companies');
    const live=new Map((await collection.get()).docs.map(doc=>[doc.id, doc.data()]));
    const writes=[];
    let added=0, updated=0, removed=0;

    for (const { id, ...data } of companies) {
        const liveData=live.get(id);
        live.delete(id);
        const changedFields=FIELDS.filter(field=>liveData?.[field]!==data[field]);
        if (!changedFields.length) continue;

        if (liveData) {
            updated++;
            console.log(`Update ${data.name}: ${changedFields.join(', ')}`);
        } else {
            added++;
            console.log(`Add    ${data.name}`);
        }
        writes.push(batch=>batch.set(collection.doc(id), data));
    }
    for (const [id, data] of live) { //what is left is not in all-companies.json
        removed++;
        console.log(`Remove ${data.name}${deleteRemoved ? '' : ' (skipped without --delete-removed)'}`);
        if (deleteRemoved)
            writes.push(batch=>batch.delete(collection.doc(id)));
    }

    console.log(`\n${added} to add, ${updated} to update, ${removed} to remove`);
    if (apply) {
        await commitInBatches(writes);
        console.log(`Uploaded ${writes.length} changes.`);
    } else {
        console.log('Nothing was uploaded. Run again with --apply to upload.');
    }
}

main().catch(error=>{
    console.error(error.message);
    process.exitCode=1;
});
