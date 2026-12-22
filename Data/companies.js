// Reads, writes, and validates all-companies.json, the single source of truth for the companies in Firestore

const fs=require('fs');
const path=require('path');

const COMPANIES_PATH=path.join(__dirname, 'all-companies.json');

// Roughly the area each region covers. Catches geocoding mistakes.
const REGION_BOUNDS={
    'bay-area': { minLat: 37.1, maxLat: 38.6, minLng: -122.9, maxLng: -121.2 },
    'nyc': { minLat: 40.47, maxLat: 40.92, minLng: -74.26, maxLng: -73.7 },
    'seattle': { minLat: 47.0, maxLat: 48.0, minLng: -122.8, maxLng: -121.5 }
};

/** @typedef {{ id: string; name: string; address: string; lat: number; lng: number; imageName: string; description: string; wikipediaSlug: string; isHeadquarters: boolean; region: string }} Company */

// Every field is required because the iOS app does not show a company that is missing one or has the wrong type
const FIELD_TYPES={
    id: 'string',
    name: 'string',
    address: 'string',
    lat: 'number',
    lng: 'number',
    imageName: 'string',
    description: 'string',
    wikipediaSlug: 'string', //empty when there is no Wikipedia article
    isHeadquarters: 'boolean',
    region: 'string'
};

function readCompanies() {
    return JSON.parse(fs.readFileSync(COMPANIES_PATH, 'utf8'));
}

function writeCompanies(companies) {
    fs.writeFileSync(COMPANIES_PATH, JSON.stringify(companies, null, 4)+'\n');
}

/** @returns {string[]} problems, empty if valid */
function validate(companies) {
    const problems=[];
    const seenIds=new Set(), seenNames=new Set();

    for (const company of companies) {
        const label=company.name || company.id || JSON.stringify(company);

        for (const [field, type] of Object.entries(FIELD_TYPES)) {
            if (typeof company[field]!==type)
                problems.push(`${label}: ${field} should be a ${type} but is ${JSON.stringify(company[field])}`);
            else if (type==='string' && field!=='wikipediaSlug' && !company[field].trim())
                problems.push(`${label}: ${field} is empty`);
        }
        for (const field of Object.keys(company))
            if (!(field in FIELD_TYPES))
                problems.push(`${label}: unknown field ${field}`);

        if (seenIds.has(company.id)) problems.push(`${label}: duplicate id ${company.id}`);
        if (seenNames.has(company.name)) problems.push(`${label}: duplicate name`);
        seenIds.add(company.id);
        seenNames.add(company.name);

        const bounds=REGION_BOUNDS[company.region];
        if (!bounds)
            problems.push(`${label}: unknown region ${company.region}`);
        else if (company.lat<bounds.minLat || company.lat>bounds.maxLat || company.lng<bounds.minLng || company.lng>bounds.maxLng)
            problems.push(`${label}: ${company.lat}, ${company.lng} is outside of ${company.region}`);
    }

    return problems;
}

module.exports={ FIELD_TYPES, readCompanies, writeCompanies, validate };

if (require.main===module) {
    const companies=readCompanies();
    const problems=validate(companies);
    problems.forEach(problem=>console.error(problem));
    console.log(`${companies.length} companies, ${problems.length} problems`);
    process.exitCode=problems.length ? 1 : 0;
}
