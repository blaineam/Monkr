// The sizes behind Monkr's 3D phones.
//
// Every model is made here, in code, from three public things: the size and thickness on the maker's own spec page,
// the front frame art Monkr already ships (where the band and screen sit, measured in art pixels), and, for the
// buttons and the camera side, positions measured from the small pictures in Apple's public iPhone User Guide ("Learn the
// location of the cameras, buttons..."), front and back agreeing within a quarter of a millimetre. Shapes and heights are
// ours, judged by eye. No bought or downloaded mesh is used, and no logo is drawn.
//
//   size    width, height, thickness in mm (spec page)
//   art     frame art size, px
//   rails   outer edge of the band in the art: left, right, top, bottom
//   diag    how far the band's corner is cut back along x and y at 45 degrees, px
//   screen  screen opening in the art: x, y, width, height; and its corner radius
//   island  camera cut-out inside the screen: left, right, top, bottom (px from the screen's corner)
//   left / right   button runs down each side, px in the art
//   control Camera Control: middle, mm from the top (it differs by model; it is as long as the side button, 17.7 mm)
//   back    which camera side to build (null: only the neutral body exists)
//   cams    what stands on it, mm from the left and top edges as seen from behind

const CONTROL = 17.7;
const control = (middle) => [middle - CONTROL / 2, middle + CONTROL / 2];
const pro = { deck: [4.39, 44.4], glass: 49.33, lens: [[14.34, 14.37], [14.34, 34.38], [31.66, 24.44]], flash: [57.4, 14.37], lidar: [57.4, 34.36], mic: [57.4, 24.42] };
const max = { deck: [4.43, 44.73], glass: 49.22, lens: [[14.55, 14.51], [14.55, 34.0], [32.59, 24.11]], flash: [64.2, 13.93], lidar: [64.2, 34.15], mic: [64.2, 24.05] };
const seventeen = { deck: [4.05, 41.68], width: 20.4, lens: [[13.92, 14.14], [13.92, 31.58]], flash: [30.73, 22.87], mic: [20.82, 22.86] };
const air = { deck: [5.12, 29.55], width: 65.4, lens: [[17.5, 17.32]], flash: [58.12, 17.33], mic: [51.11, 17.33] };

export const PHONES = {
	'iphone-18-pro': { size: [71.9, 150.0, 8.75], art: [1350, 2760], rails: [25, 1326, 22, 2738], diag: 69, screen: [72, 69, 1206, 2622], radius: 196, island: [463, 745, 43, 151], left: [[580, 705], [797, 1000], [1054, 1257]], right: [[880, 1201]], back: 'plateau', control: control(98.3), cams: pro },
	'iphone-18-pro-max': { size: [78.0, 163.4, 8.75], art: [1470, 3000], rails: [29, 1441, 20, 2979], diag: 69, screen: [75, 66, 1320, 2868], radius: 198, island: [521, 802, 44, 151], left: [[579, 704], [796, 999], [1053, 1256]], right: [[866, 1186]], back: 'plateau', control: control(112.8), cams: max },
	'iphone-17-pro': { size: [71.9, 150.0, 8.75], art: [1508, 3278], rails: [104, 1405, 281, 2997], diag: 69, screen: [151, 328, 1206, 2623], radius: 196, island: [417, 790, 44, 151], left: [[840, 965], [1057, 1260], [1314, 1517]], right: [[1140, 1460]], back: 'plateau', control: control(98.3), cams: pro },
	'iphone-17-pro-max': { size: [78.0, 163.4, 8.75], art: [1650, 3585], rails: [119, 1531, 313, 3272], diag: 69, screen: [165, 358, 1320, 2869], radius: 198, island: [474, 847, 45, 152], left: [[872, 997], [1089, 1292], [1346, 1549]], right: [[1159, 1479]], back: 'plateau', control: control(112.8), cams: max },
	'iphone-17': { size: [71.5, 149.6, 7.95], art: [1508, 3278], rails: [107, 1401, 285, 2992], diag: 68, screen: [151, 328, 1206, 2623], radius: 196, island: [417, 790, 43, 150], left: [[840, 965], [1057, 1260], [1314, 1517]], right: [[1126, 1447]], back: 'pill', control: control(97.55), cams: seventeen },
	'iphone-17-air': { size: [74.7, 156.2, 5.64], art: [1575, 3420], rails: [112, 1464, 296, 3123], diag: 69, screen: [158, 342, 1260, 2736], radius: 196, island: [443, 817, 61, 169], left: [[869, 993], [1086, 1288], [1343, 1545]], right: [[1138, 1458]], back: 'bar', control: control(105.15), cams: air },
	// Neutral body only: the size keeps the proportions right, and nothing on it copies a particular phone.
	'iphone-16-pro-max': { size: [77.6, 163.0, 8.25], art: [1650, 3587], rails: [122, 1529, 316, 3271], diag: 68, screen: [165, 359, 1320, 2869], radius: 196 },
	'iphone-16-pro': { size: [71.5, 149.6, 8.25], art: [1508, 3279], rails: [108, 1400, 285, 2994], diag: 68, screen: [151, 328, 1206, 2623], radius: 196 },
	'iphone-16-plus': { size: [77.8, 160.9, 7.8], art: [1613, 3496], rails: [102, 1510, 292, 3204], diag: 66, screen: [162, 350, 1290, 2797], radius: 177 },
	'iphone-16': { size: [71.6, 147.6, 7.8], art: [1474, 3194], rails: [88, 1385, 261, 2934], diag: 66, screen: [148, 318, 1179, 2557], radius: 177 },
	'iphone-15-pro-max': { size: [76.7, 159.9, 8.25], art: [1613, 3495], rails: [112, 1500, 301, 3195], diag: 63, screen: [162, 349, 1290, 2797], radius: 177 },
	'iphone-15-pro': { size: [70.6, 146.6, 8.25], art: [1474, 3195], rails: [97, 1374, 271, 2925], diag: 63, screen: [148, 319, 1179, 2557], radius: 177 },
	'iphone-15-plus': { size: [77.8, 160.9, 7.8], art: [1613, 3495], rails: [103, 1509, 292, 3204], diag: 65, screen: [162, 349, 1290, 2797], radius: 177 },
	'iphone-15': { size: [71.6, 147.6, 7.8], art: [1474, 3195], rails: [88, 1385, 260, 2934], diag: 66, screen: [148, 319, 1179, 2557], radius: 177 },
	'iphone-14-pro-max': { size: [77.6, 160.7, 7.85], art: [1613, 3495], rails: [105, 1507, 293, 3202], diag: 65, screen: [162, 350, 1290, 2796], radius: 177 },
	'iphone-14-pro': { size: [71.5, 147.5, 7.85], art: [1475, 3195], rails: [92, 1384, 263, 2933], diag: 65, screen: [148, 320, 1179, 2556], radius: 177 },
	'iphone-14-plus': { size: [78.1, 160.8, 7.8], art: [1605, 3473], rails: [99, 1507, 285, 3186], diag: 65, screen: [160, 348, 1284, 2778], radius: 160 },
	'iphone-14': { size: [71.5, 146.7, 7.8], art: [1463, 3165], rails: [85, 1378, 254, 2910], diag: 60, screen: [146, 316, 1171, 2532], radius: 150 },
	'nothing-phone': { size: [76.4, 162.1, 8.6], art: [930, 2066], rails: [59, 870, 177, 1889], diag: 32, screen: [93, 207, 744, 1652], radius: 80 },
	'pixel-7-pro': { size: [76.6, 162.9, 8.9], art: [600, 1301], rails: [45, 555, 110, 1198], diag: 12, screen: [60, 130, 480, 1041], radius: 26 }
};

// Finishes, as sRGB: band and shell, back glass, camera collars, antenna breaks, and how polished the band is (0...1).
// Judged against the frame art's own band colour. A neutral body uses the band colour alone.
const finish = (metal, back = metal, ring = metal, band = metal, gloss = 0) => ({ metal, back, ring, band, gloss });
const pro18 = {
	black: finish('#3b3a3d', '#2e2e31', '#4a494d', '#38383a'), silver: finish('#dcdcdc', '#e6e6e6', '#e2e2e2', '#d4d4d2'),
	burgundy: finish('#8a4a58', '#8d5560', '#93606c', '#7a4a54'), glacier: finish('#b7c7dc', '#c0cfe2', '#c6d3e4', '#abbace')
};
const pro17 = {
	'cosmic-orange': finish('#f0803c', '#ef9156', '#f39a63', '#e08a55'), 'deep-blue': finish('#434e6b', '#3f4963', '#56617d', '#48526b'),
	silver: finish('#dcdcdc', '#e6e6e6', '#e2e2e2', '#d4d4d2')
};
export const FINISHES = {
	'iphone-18-pro': pro18, 'iphone-18-pro-max': pro18, 'iphone-17-pro': pro17, 'iphone-17-pro-max': pro17,
	'iphone-17': {
		black: finish('#3a3b3e', '#2c2d30', '#4a4b4e', '#38393b'), white: finish('#dededc', '#efefed', '#e6e6e4', '#d6d6d3'),
		lavender: finish('#c3b8d2', '#cfc4de', '#d0c7dc', '#b8aec6'), 'mist-blue': finish('#a3b4cf', '#9fb2d0', '#b3c1d8', '#a9b7cd'),
		sage: finish('#a3ae8c', '#a9b492', '#b4bda0', '#9aa585')
	},
	'iphone-17-air': {
		'cloud-white': finish('#e2e2e0', '#efefed', '#ececea', '#d6d6d4', 0.9), 'light-gold': finish('#e0d2b8', '#ece2cf', '#eadec8', '#d3c7b0', 0.9),
		'sky-blue': finish('#c9d8e6', '#d0deea', '#dbe5ee', '#bfcedb', 0.9), 'space-black': finish('#3a3a3e', '#1f1f22', '#4a4a4e', '#333336', 0.9)
	}
};
