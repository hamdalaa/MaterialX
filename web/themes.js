// Shared by the dashboard, preference validation and native artwork builder.
export const tones=['mint','sky','iris','rose','coral','honey','lime','forest','lagoon','cobalt','orchid','slate'];
export const motifs={
 Bloom:`
  <path fill="var(--leaf)" d="M-90 76Q226 113 296 386T521 825H-90Z"/>
  <path fill="var(--stem)" d="M-80 193C78 290 194 407 221 602S313 824 445 828H-80Z"/>
  <g transform="translate(669 139) rotate(19)" fill="var(--bloom)">
   ${Array.from({length:9},(_,i)=>`<ellipse rx="70" ry="155" cy="-114" transform="rotate(${40*i})"/>`).join('')}
   <circle r="84" fill="var(--heart)"/>
  </g>
  <path fill="var(--sprout)" d="M852 803H420C432 615 543 543 697 511C720 436 769 391 852 376Z"/>
  <g transform="translate(81 608) rotate(8)" fill="var(--petal)">
   ${Array.from({length:8},(_,i)=>`<ellipse rx="67" ry="128" cy="-91" transform="rotate(${45*i})"/>`).join('')}
   <circle r="75" fill="var(--seed)"/>
  </g>
  <path fill="var(--shine)" d="M161 125Q161 174 209 174Q161 174 161 223Q161 174 113 174Q161 174 161 125M652 488Q652 517 680 517Q652 517 652 546Q652 517 624 517Q652 517 652 488"/>
`,
 Orbit:`<circle cx="666" cy="120" r="272" fill="var(--leaf)"/>
  <circle cx="666" cy="120" r="196" fill="var(--stem)"/>
  <circle cx="666" cy="120" r="120" fill="var(--petal)"/>
  <circle cx="666" cy="120" r="44" fill="var(--seed)"/>
  <path fill="var(--bloom)" d="M0 180A268 268 0 0 1 268 448H0Z"/>
  <path fill="var(--heart)" d="M0 258A190 190 0 0 1 190 448H0Z"/>
  <path fill="var(--leaf)" d="M0 448h268A268 268 0 0 1 0 716Z"/>
  <path fill="var(--petal)" d="M0 448h166A166 166 0 0 1 0 614Z"/>
  <path fill="var(--bloom)" d="M800 424A296 296 0 0 0 504 720H800Z"/>
  <circle cx="116" cy="102" r="38" fill="var(--shine)"/>`,
 Ripple:`<path fill="var(--bloom)" d="M0 330Q90 330 160 173T420 80T800 211V0H0Z"/>
  <path fill="var(--heart)" d="M0 209Q68 211 131 75T450 0H0Z"/>
  <path fill="var(--leaf)" d="M0 426C260 693 463 111 800 295V720H0Z"/>
  <path fill="var(--stem)" d="M0 473C260 764 490 167 800 363V720H0Z"/>
  <path fill="var(--petal)" d="M0 529C260 842 515 221 800 442V720H0Z"/>
  <path fill="var(--seed)" d="M0 603C260 900 515 321 800 534V720H0Z"/>
  <circle cx="650" cy="158" r="61" fill="var(--shine)"/>`,
 Peaks:`<circle cx="649" cy="234" r="92" fill="var(--shine)"/>
  <path fill="var(--bloom)" d="M0 418 165 149 352 392 485 240 800 472V720H0Z"/>
  <path fill="var(--heart)" d="M0 418 165 149 112 376 355 564H0Z"/>
  <path fill="var(--leaf)" d="M0 520 307 329 548 435 800 238V720H0Z"/>
  <path fill="var(--petal)" d="M0 422Q143 502 350 539T800 370V720H0Z"/>
  <path fill="var(--seed)" d="M0 690Q175 461 461 552T800 642V720H0Z"/>
  <path fill="var(--shine)" d="M80 101q0 22 22 22-22 0-22 22 0-22-22-22 22 0 22-22"/>`,
 Pebbles:`<g transform="rotate(-29 400 360)">
  <rect x="-94" y="36" width="218" height="477" rx="109" fill="var(--stem)"/>
  <rect x="143" y="-256" width="227" height="456" rx="113" fill="var(--bloom)"/>
  <circle cx="256" cy="331" r="113" fill="var(--petal)"/>
  <rect x="143" y="462" width="227" height="470" rx="113" fill="var(--seed)"/>
  <rect x="390" y="45" width="211" height="473" rx="105" fill="var(--leaf)"/>
  <circle cx="496" cy="643" r="105" fill="var(--heart)"/>
  <circle cx="722" cy="186" r="102" fill="var(--shine)"/>
  <rect x="621" y="307" width="214" height="489" rx="107" fill="var(--petal)"/>
  </g>`,
 Mosaic:`<g transform="translate(0 -40)">
  <path fill="var(--bloom)" d="M0 0h200v200A200 200 0 0 1 0 0M600 400h200v200A200 200 0 0 1 600 400"/>
  <path fill="var(--leaf)" d="M200 200A200 200 0 0 1 400 0v200ZM400 200h200v200H400ZM0 400h200v200H0Z"/>
  <circle cx="500" cy="100" r="100" fill="var(--petal)"/>
  <path fill="var(--stem)" d="M600 0a200 200 0 0 1 200 200H600ZM0 200a200 200 0 0 1 200 200H0ZM200 600a200 200 0 0 1 200-200v200ZM400 600h200v200H400Z"/>
  <path fill="var(--seed)" d="M600 400a200 200 0 0 1 200-200 200 200 0 0 1-200 200M0 600a200 200 0 0 1 200-200 200 200 0 0 1-200 200"/>
  <circle cx="300" cy="300" r="100" fill="var(--heart)"/>
  <circle cx="100" cy="300" r="47" fill="var(--shine)"/>
  <circle cx="700" cy="700" r="100" fill="var(--heart)"/>
  <path fill="var(--petal)" d="M200 600h200v200a200 200 0 0 1-200-200M400 400h200v200a200 200 0 0 1-200-200"/>
  </g>`,
 Pop:`<path fill="var(--leaf)" d="M0 80Q210 68 302 305T800 452V720H0Z"/>
  <g transform="translate(131 217) rotate(-14)" fill="#4285f4">
   ${Array.from({length:8},(_,i)=>`<rect x="-26" y="-142" width="52" height="159" rx="26" transform="rotate(${45*i})"/>`).join('')}
   <circle r="38" fill="var(--shine)"/>
  </g>
  <path d="M596 129c157-42-2 225 158 168" stroke="#ea5145" stroke-width="65" stroke-linecap="round" fill="none"/>
  <path d="M-18 485 195 609" stroke="#fbbc04" stroke-width="98" stroke-linecap="round"/>
  <circle cx="698" cy="586" r="124" fill="#34a853"/>
  <path d="M639 573q47-25 100-15" stroke="var(--wash)" stroke-width="29" stroke-linecap="round" fill="none"/>
  <path fill="var(--heart)" d="M580 329q0 71 71 71-71 0-71 71 0-71-71-71 71 0 71-71"/>
  <circle cx="236" cy="448" r="37" fill="var(--shine)"/>`,
 Plain:''
};
export const patterns=Object.keys(motifs);
