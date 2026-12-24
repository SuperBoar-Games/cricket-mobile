// Prints the web pages' jerseys, emblems and lands of the map as JSON for assets.py and map.py. Run with bun; the argument is the full path of their folder.
const from = process.argv[2];
const { JERSEYS, SHIRT } = await import(`${from}/src/art/jerseys.ts`);
const { EMBLEM_ART } = await import(`${from}/src/art/emblems.ts`);
const { ISLANDS } = await import(`${from}/src/home/map.ts`);
const lands = Object.fromEntries(Object.entries<{ land: object }>(ISLANDS).map(([region, { land }]) => [region, land]));
console.log(JSON.stringify({ jerseys: JERSEYS, shirt: SHIRT, emblems: EMBLEM_ART, lands }));

export {};
