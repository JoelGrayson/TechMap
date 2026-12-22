// Completes the new entries in all-companies.json: adds an id, lat/lng, and a logo to those missing them.
// To move a company, change its address and delete its lat and lng, then run this.

const path=require('path');
require('dotenv').config({ path: path.join(__dirname, '.env') });
const fs=require('fs');
const NodeGeocoder=require('node-geocoder');
const axios=require('axios');
const uuid=require('uuid').v4;
const { readCompanies, writeCompanies, validate }=require('./companies');

const LOGOS_PATH=path.join(__dirname, 'images', 'logos');

const CONCURRENCY=10;

const geocoder=NodeGeocoder({
    provider: 'google',
    apiKey: process.env.GCLOUD_API_KEY
});

async function downloadLogo(imageName) {
    const domain=imageName.replace(/\.jpg$/, '');
    const res=await axios.get(`https://img.logo.dev/${domain}`, {
        params: { token: process.env.LOGO_PUBLIC_TOKEN, fallback: '404' }, //an error instead of a made up logo
        responseType: 'arraybuffer'
    });
    fs.writeFileSync(path.join(LOGOS_PATH, imageName), res.data);
}

async function main() {
    fs.mkdirSync(LOGOS_PATH, { recursive: true });
    const existingLogos=new Set(fs.readdirSync(path.join(__dirname, 'images'), { recursive: true }).map(file=>path.basename(file)));
    const companies=readCompanies();

    async function complete(company) {
        company.id??=uuid();

        if (company.lat===undefined || company.lng===undefined) {
            const [result]=await geocoder.geocode(company.address);
            if (result) {
                company.lat=result.latitude;
                company.lng=result.longitude;
                console.log(`Geocoded ${company.name}: ${result.formattedAddress}`);
            } else {
                console.error(`Could not geocode ${company.name}: ${company.address}`);
            }
        }

        if (!existingLogos.has(company.imageName)) {
            existingLogos.add(company.imageName); //before downloading so that two offices of a company don't both download it
            try {
                await downloadLogo(company.imageName);
                console.log(`Downloaded ${company.imageName}`);
            } catch (error) {
                console.error(`Could not download ${company.imageName}: ${error.response?.status ?? error.code}`); //not error.message or config, which can include the token
            }
        }
    }

    for (let i=0; i<companies.length; i+=CONCURRENCY)
        await Promise.all(companies.slice(i, i+CONCURRENCY).map(complete));

    writeCompanies(companies);
    validate(companies).forEach(problem=>console.error(problem));
}

main();
