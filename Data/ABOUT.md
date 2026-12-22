`all-companies.json` is the source of truth for the companies. Both the iOS app and [the website](https://joelgrayson.com/techmap) read them from Firestore, so edit the JSON and then upload it.

## Changing companies
Run these from this folder after `npm install`.

1. Edit `all-companies.json`.
    * To add a company, leave out `id`, `lat`, and `lng`. `imageName` is its domain plus `.jpg`, like `apple.com.jpg`. Leave `wikipediaSlug` empty if there is no article.
    * To move a company, change `address` and delete `lat` and `lng`. Keep the `id` because users' checkmarks refer to it.
    * To remove a company, delete its entry. Users who visited it will no longer see it in their list.
2. `npm run geocode` fills in the missing ids and coordinates and downloads the missing logos into `images/logos`. Coordinates that were nudged by hand are left alone.
3. `npm run validate` checks for missing fields, duplicates, and coordinates outside of the region.
4. Copy the new logos to `public/image/techmap/logos` in the joelgrayson.com repository and deploy it. Do this before uploading so the app doesn't show companies without logos.
5. `npm run upload` shows what would change in Firestore. Add `-- --apply` to upload, and `-- --apply --delete-removed` to also delete the removed companies.

## Folders
* `1-raw-company-list` and `2-geocoded` are the original research. They are not used anymore.
* `firestore-rules.txt` is a copy of the rules, which are deployed from the Firebase console.

## Which regions
I only include Seattle, NY, and SF because those are the cities that have the most interesting companies.
I did not include Boston and Austin because there were not that many interesting companies that people would know about.
