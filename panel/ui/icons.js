const paths={
 board:'M3 3h7v8H3z M14 3h7v5h-7z M3 15h7v6H3z M14 12h7v9h-7z',
 console:'M4 5l7 7-7 7 M13 19h8',
 users:'M15 20v-1a5 5 0 0 0-5-5H7a5 5 0 0 0-5 5v1 M12 7a3.5 3.5 0 1 1-7 0 3.5 3.5 0 1 1 7 0 M16 4a3.5 3.5 0 0 1 0 7 M17 14a5 5 0 0 1 5 5v1',
 file:'M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z M14 2v6h6 M8 12h8 M8 16h6',
 folder:'M2 7V5a2 2 0 0 1 2-2h5l3 3h8a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z M2 10h20',
 settings:'M3 6h4m4 0h10M3 12h10m4 0h4M3 18h5m4 0h9 M11 6a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M17 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M12 18a2 2 0 1 1-4 0 2 2 0 1 1 4 0',
 globe:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M2 12h20 M12 2q-9 10 0 20 9-10 0-20',
 backup:'M3 5v6h6 M3.1 11A9 9 0 1 1 5 18 M12 7v5l3 2',
 box:'M3 7l9-5 9 5v10l-9 5-9-5z M3 7l9 5 9-5 M12 12v10 M7.5 4.5l9 5',
 pulse:'M2 12h5l3-9 4 18 3-9h5', refresh:'M20 5v6h-6 M4 19v-6h6 M20 11a8 8 0 0 0-15-3 M4 13a8 8 0 0 0 15 3',
 copy:'M9 8h10a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2 M16 5V4a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2',
 chevron:'M6 9l6 6 6-6', right:'M9 6l6 6-6 6', up:'M5 10l7-7 7 7 M12 3v18',
 play:'M6 4l14 8-14 8z', stop:'M5 5h14v14H5z', close:'M6 6l12 12M6 18L18 6',
 bolt:'M13.5 2L4 14h6l-.5 8L20 10h-7z', menu:'M3 6h18M3 12h18M3 18h18',
 disk:'M2 15l3-10h14l3 10 M2 15h20v5H2z M6 17.5h1 M10 17.5h1',
 chip:'M5 5h14v14H5z M9 9h6v6H9z M9 2v3 M15 2v3 M9 19v3 M15 19v3 M2 9h3 M2 15h3 M19 9h3 M19 15h3',
 layers:'M2 7l10-5 10 5-10 5z M2 12l10 5 10-5 M2 17l10 5 10-5',
 shield:'M12 2l9 4v5c0 6-5 9-9 11-4-2-9-5-9-11V6z M8 12l3 3 5-6',
 expand:'M14 4h6v6 M20 4l-7 7 M10 20H4v-6 M4 20l7-7',
 check:'M4 12l5 5L20 6',search:'M18 10a8 8 0 1 1-16 0 8 8 0 1 1 16 0 M16 16l6 6',
 save:'M4 3h12l5 5v13H3V3z M7 3v6h9V3 M7 21v-8h10v8',
 arrow:'M4 12h16 M13 5l7 7-7 7', cloud:'M6 19a5 5 0 1 1 1-9 6 6 0 0 1 12 1 4 4 0 1 1-1 8z',
 send:'M3 3l19 9-19 9 4-9z M7 12h15', pause:'M7 5v14 M17 5v14', plus:'M12 4v16 M4 12h16',
 warning:'M12 3L1.5 21h21z M12 10v4 M12 17v.3',time:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M12 6v6l4 2',
 server:'M3 3h18v7H3z M3 14h18v7H3z M7 6.5h1 M7 17.5h1',
 link:'M8 11l-3 3a4 4 0 1 0 5 5l3-3 M11 8l3-3a4 4 0 1 1 5 5l-3 3 M8 16l8-8',
 tower:'M4 20v-2 M9 20v-6 M14 20V9 M19 20V4', heart:'M2 5h3V3h5v2h4V3h5v2h3v7h-3v3h-3v3h-3v2h-2v-2H8v-3H5v-3H2z',
 more:'M5 12h.2 M12 12h.2 M19 12h.2', download:'M4 16v5h16v-5 M12 3v13 M7 11l5 5 5-5'
};
function icon(key,size=18) {
  return `<svg width="${size}" height="${size}" aria-hidden="true" viewBox="0 0 24 24" fill="${['play','stop','heart'].includes(key)?'currentColor':'none'}" stroke="currentColor" stroke-width="${key==='more'?4:1.75}" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[key]}"/></svg>`;
}
