/**
  Copyright (C) 2016-2017 by Snapmaker, Inc.
  All rights reserved.

   Snapmaker (Marlin) post processor configuration for the rotary module (B axis).
   Shares most of its code with snapmaker.cps.

*/

description = "Snapmaker CNC with rotary module (2.0, Artisan)";
vendor = "SNAPMAKER";
vendorUrl = "http://www.snapmaker.com";
legal = "Copyright (C) 2016-2018 by Snapmaker, Inc.";
certificationLevel = 2;
minimumRevision = 45702;

longDescription = "4-axis milling post for Snapmaker 2.0 and Artisan with the rotary module. The origin must be on the rotation axis, with Y along it. Select your machine and CNC module in the post properties.";

extension = ".cnc";
setCodePage("ascii");

capabilities = CAPABILITY_MILLING;
tolerance = spatial(0.002, MM);

minimumChordLength = spatial(0.01, MM);
minimumCircularRadius = spatial(0.01, MM);
maximumCircularRadius = spatial(1000, MM);
minimumCircularSweep = toRad(0.01);
maximumCircularSweep = toRad(180);
allowHelicalMoves = true;
allowedCircularPlanes = 0; // circular interpolation is not supported (the job header does not track arcs either)



// user-defined properties
properties = {
  machine: {
    title: "Machine and CNC module",
    description: "Sets the speed range of the spindle. A wrong selection makes the spindle turn too fast or too slow.",
    group: "preferences",
    type: "enum",
    values: [
      {title:"Artisan, 200W CNC module", id:"artisan-200w"},
      {title:"2.0 A350, 200W CNC module", id:"a350-200w"},
      {title:"2.0 A250, 200W CNC module", id:"a250-200w"},
      {title:"2.0 A350, 50W CNC module (standard)", id:"a350-50w"},
      {title:"2.0 A250, 50W CNC module (standard)", id:"a250-50w"}
    ],
    value: "artisan-200w",
    scope: "post"
  },
  parkPosition: {
    title: "Park position",
    description: "Where the machine moves after the program. Z is always raised first, then B returns to 0.",
    group: "preferences",
    type: "enum",
    values: [
      {title:"Z to the top, workpiece to the front", id:"front"},
      {title:"X0 Y0 at the safe height", id:"origin"},
      {title:"Only raise Z", id:"none"}
    ],
    value: "front",
    scope: "post"
  },
  rapidFeed: {
    title: "Rapid feedrate",
    description: "Feedrate of rapid moves (G0) in mm/min.",
    group: "preferences",
    type: "number",
    value: 3000,
    scope: "post"
  },
  rotationClearance: {
    title: "Rotation clearance",
    description: "Distance in mm between the tool and the outermost edge of the stock while the workpiece turns between operations.",
    group: "preferences",
    type: "number",
    value: 10,
    scope: "post"
  },
  reverseRotation: {
    title: "Reverse rotation",
    description: "Turn the B axis the other way. Only needed if the result is mirrored.",
    group: "preferences",
    type: "boolean",
    value: false,
    scope: "post"
  },
  checkOrigin: {
    title: "Check origin",
    description: "Reject programs with an origin outside of the stock, it is most likely not on the rotation axis. Turn this off if the stock is clamped beside the axis.",
    group: "preferences",
    type: "boolean",
    value: true,
    scope: "post"
  },
  writeHeader: {
    title: "Write job header",
    description: "Write frame, time estimate and preview image in the format of Snapmaker Luban.",
    group: "formats",
    type: "boolean",
    value: true,
    scope: "post"
  },
  writePreview: {
    title: "Write preview image",
    description: "Include a preview image in the job header.",
    group: "formats",
    type: "boolean",
    value: true,
    scope: "post"
  },
  writeMachine: {
    title: "Write machine",
    description: "Output the machine and CNC module as comments.",
    group: "formats",
    type: "boolean",
    value: true,
    scope: "post"
  },
  showSequenceNumbers: {
    title: "Use sequence numbers",
    description: "Use sequence numbers for each block of outputted code.",
    group: "formats",
    type: "boolean",
    value: false,
    scope: "post"
  },
  sequenceNumberStart: {
    title: "Start sequence number",
    description: "The number at which to start the sequence numbers.",
    group: "formats",
    type: "integer",
    value: 10,
    scope: "post"
  },
  sequenceNumberIncrement: {
    title: "Sequence number increment",
    description: "The amount by which the sequence number is incremented by in each block.",
    group: "formats",
    type: "integer",
    value: 1,
    scope: "post"
  },
  separateWordsWithSpace: {
    title: "Separate words with space",
    description: "Adds spaces between words if selected.",
    group: "formats",
    type: "boolean",
    value: true,
    scope: "post"
  }
};

// CNC modules. M3 P sets the speed in percent of maxSpeed on all of them. M3 S does not work
// everywhere: it is RPM for the 200W module, but the 50W module does not support RPM.
// toolHead is the name that Snapmaker Luban uses in the job header.
var MODULE_200W = {name:"200W CNC module", toolHead:"levelTwoCNCToolheadForSM2", minSpeed:8000, maxSpeed:18000};
var MODULE_50W = {name:"50W CNC module", toolHead:"standardCNCToolheadForSM2", minSpeed:6000, maxSpeed:12000};

var MACHINES = {
  "artisan-200w": {name:"Artisan", series:"A400", module:MODULE_200W},
  "a350-200w": {name:"2.0 A350", series:"Snapmaker 2.0 A350", module:MODULE_200W},
  "a250-200w": {name:"2.0 A250", series:"Snapmaker 2.0 A250", module:MODULE_200W},
  "a350-50w": {name:"2.0 A350", series:"Snapmaker 2.0 A350", module:MODULE_50W},
  "a250-50w": {name:"2.0 A250", series:"Snapmaker 2.0 A250", module:MODULE_50W}
};
var machine; // selected entry of MACHINES
var cncModule;

var gFormat = createFormat({prefix:"G", decimals:0});
var mFormat = createFormat({prefix:"M", decimals:0});

var xyzFormat = createFormat({decimals:(unit == MM ? 3 : 4), trim:false});
var feedFormat = createFormat({decimals:(unit == MM ? 1 : 2)});
// var toolFormat = createFormat({decimals:0});
var abcFormat = createFormat({decimals:3, trim:false}); // degrees
var rpmFormat = createFormat({decimals:0});
var secFormat = createFormat({decimals:3, forceDecimal:true}); // seconds - range 0.001-1000
// var taperFormat = createFormat({decimals:1, scale:DEG});

var xOutput = createVariable({prefix:"X", force:true}, xyzFormat);
var yOutput = createVariable({prefix:"Y", force:true}, xyzFormat);
var zOutput = createVariable({prefix:"Z", force:true}, xyzFormat);
var bOutput = createVariable({prefix:"B"}, abcFormat); // only written if it changes
var feedOutput = createVariable({prefix:"F", force:true}, feedFormat);

// circular output
var iOutput = createReferenceVariable({prefix:"I", force:true}, xyzFormat);
var jOutput = createReferenceVariable({prefix:"J", force:true}, xyzFormat);
// var kOutput = createReferenceVariable({prefix:"K", force:true}, xyzFormat);

var gMotionModal = createModal({force:true}, gFormat); // modal group 1 // G0-G3, ...
// var gPlaneModal = createModal({onchange:function () {gMotionModal.reset();}}, gFormat); // modal group 2 // G17-19
var gAbsIncModal = createModal({}, gFormat); // modal group 3 // G90-91
// var gFeedModeModal = createModal({}, gFormat); // modal group 5 // G93-94
var gUnitModal = createModal({}, gFormat); // modal group 6 // G20-21

// collected state
var sequenceNumber;
var currentWorkOffset;
var stockRadius = 0; // distance between the rotation axis and the outermost edge of the stock
var requestedSpeed = 0; // spindle speed Fusion 360 asked for last
var spindlePower = 0; // percentage the spindle runs at, 0 = off
var positionUnknown = false; // custom code may have moved the tool after the last operation

// ---------------------------------------------------------------------------
// Job header (Luban format): frame, time estimate and preview
//
// The program is written to a buffer first. While the moves are output they are
// also recorded here, so frame and time match the G-code exactly. onClose()
// then writes the header followed by the buffered program.
//
// All coordinates are tool center positions in the work coordinate system, B is in degrees.
// ---------------------------------------------------------------------------

// limits of the Snapmaker 2.0 and Artisan firmware
var MAX_FEED_Z = 2400; // mm/min
var MAX_FEED_B = 2700; // degrees/min
var PREVIEW_SIZE = 480; // pixels, square

var job = {
  box: undefined, // frame of all moves except the final park moves
  position: {x:0, y:0, z:undefined, b:0}, // jobs are started at work X0 Y0 B0
  seconds: 0,
  maxFeed: 0,
  moves: [] // flat list for the preview: x on the unrolled surface, y, z, 1 = cutting / 0 = rapid / 2 = not drawn
};

/** Records a move. Coordinates may be undefined if the axis does not move. */
function trackMove(x, y, z, b, feed, isRapid, isParking) {
  var from = job.position;
  var to = {
    x: x === undefined ? from.x : x,
    y: y === undefined ? from.y : y,
    z: z === undefined ? from.z : z,
    b: b === undefined ? from.b : b
  };
  var dx = to.x - from.x;
  var dy = to.y - from.y;
  var dz = (from.z === undefined || to.z === undefined) ? 0 : to.z - from.z;
  var db = to.b - from.b;
  var speed = isRapid ? getProperty("rapidFeed") : feed;
  if (speed > 0) {
    // the firmware counts degrees like millimeters, see getMachineFeed()
    var minutes = Math.max(
      Math.sqrt(dx * dx + dy * dy + dz * dz + db * db) / speed,
      Math.abs(dz) / MAX_FEED_Z,
      Math.abs(db) / MAX_FEED_B
    );
    job.seconds += minutes * 60;
  }
  job.position = to;
  if (isParking) {
    return;
  }

  if (!job.box) {
    job.box = {minX:to.x, maxX:to.x, minY:to.y, maxY:to.y, minZ:to.z, maxZ:to.z, minB:to.b, maxB:to.b};
  } else {
    job.box.minX = Math.min(job.box.minX, to.x);
    job.box.maxX = Math.max(job.box.maxX, to.x);
    job.box.minY = Math.min(job.box.minY, to.y);
    job.box.maxY = Math.max(job.box.maxY, to.y);
    job.box.minZ = Math.min(job.box.minZ, to.z);
    job.box.maxZ = Math.max(job.box.maxZ, to.z);
    job.box.minB = Math.min(job.box.minB, to.b);
    job.box.maxB = Math.max(job.box.maxB, to.b);
  }
  if (getProperty("writePreview")) {
    // fold all turns into one, a move across the edge of the unrolled surface is left out
    var turn = Math.floor((to.b + 180) / 360);
    var isAcross = turn != Math.floor((from.b + 180) / 360);
    job.moves.push(to.x + toRad(to.b - turn * 360) * stockRadius, to.y, to.z, isAcross ? 2 : (isRapid ? 0 : 1));
  }
}

function trackDwell(seconds) {
  job.seconds += seconds;
}

function headerNumber(value) {
  return String(Math.round(value * 1000) / 1000 + 0);
}

/** Writes the header. programLines is the number of lines following it. */
function writeJobHeader(programLines) {
  var box = job.box;
  var lines = [
    "Header Start",
    "header_type: cnc",
    "tool_head: " + cncModule.toolHead,
    "machine: " + machine.series,
    "gcode_flavor: marlin",
    "", // file_total_lines, see below
    "estimated_time(s): " + Math.round(job.seconds),
    "is_rotate: true",
    "diameter: " + headerNumber(getStockDiameter())
  ];
  if (box) {
    lines.push(
      "max_x(mm): " + headerNumber(box.maxX),
      "max_y(mm): " + headerNumber(box.maxY),
      "max_z(mm): " + headerNumber(box.maxZ),
      "max_b(mm): " + headerNumber(box.maxB),
      "min_x(mm): " + headerNumber(box.minX),
      "min_y(mm): " + headerNumber(box.minY),
      "min_b(mm): " + headerNumber(box.minB),
      "min_z(mm): " + headerNumber(box.minZ)
    );
  }
  lines.push(
    "work_speed(mm/minute): " + Math.round(job.maxFeed),
    "jog_speed(mm/minute): " + getProperty("rapidFeed")
  );
  if (box && getProperty("writePreview")) {
    lines.push("thumbnail: data:image/png;base64," + toBase64(createPreview()));
  }
  lines.push("Header End", "generated by Autodesk Fusion, Snapmaker CNC post for the rotary module");
  lines[5] = "file_total_lines: " + (lines.length + programLines);
  for (var i = 0; i < lines.length; ++i) {
    writeln(";" + lines[i]);
  }
}

/** Draws the toolpath on the unrolled surface of the stock and returns it as the bytes of a PNG file. */
function createPreview() {
  var size = PREVIEW_SIZE;
  var margin = 12;
  var shades = 8;
  // color 0 = transparent, 1 = rapid, 2.. = cutting from shallow to deep
  var palette = [0, 0, 0, 74, 82, 94];
  for (var s = 0; s < shades; ++s) {
    var t = s / (shades - 1);
    palette.push(Math.round(150 + 105 * t), Math.round(205 - 65 * t), Math.round(255 - 215 * t));
  }

  var pixels = [];
  for (var i = 0; i < size * size; ++i) {
    pixels.push(0);
  }

  var moves = job.moves;
  var box = {minX:moves[0], maxX:moves[0], minY:job.box.minY, maxY:job.box.maxY};
  for (var i = 4; i < moves.length; i += 4) {
    box.minX = Math.min(box.minX, moves[i]);
    box.maxX = Math.max(box.maxX, moves[i]);
  }
  var scale = (size - 2 * margin) / Math.max(box.maxX - box.minX, box.maxY - box.minY, 0.001);
  var left = (size - (box.maxX - box.minX) * scale) / 2;
  var top = (size - (box.maxY - box.minY) * scale) / 2;

  // depth range of the cutting moves
  var lowest = Infinity;
  var highest = -Infinity;
  for (var i = 4; i < moves.length; i += 4) {
    if (moves[i + 3] == 1 && (moves[i] != moves[i - 4] || moves[i + 1] != moves[i - 3])) {
      lowest = Math.min(lowest, moves[i + 2]);
      highest = Math.max(highest, moves[i + 2]);
    }
  }

  for (var i = 4; i < moves.length; i += 4) {
    if (moves[i + 3] == 2) {
      continue;
    }
    var x0 = left + (moves[i - 4] - box.minX) * scale;
    var y0 = top + (box.maxY - moves[i - 3]) * scale;
    var x1 = left + (moves[i] - box.minX) * scale;
    var y1 = top + (box.maxY - moves[i + 1]) * scale;
    var color = 1;
    if (moves[i + 3]) {
      var depth = highest > lowest ? (highest - moves[i + 2]) / (highest - lowest) : 1;
      color = 2 + Math.round(Math.max(0, Math.min(1, depth)) * (shades - 1));
    }
    var width = color > 1 ? 2 : 1;
    var steps = Math.max(1, Math.ceil(Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0))));
    for (var k = 0; k <= steps; ++k) {
      var px = Math.floor(x0 + (x1 - x0) * k / steps);
      var py = Math.floor(y0 + (y1 - y0) * k / steps);
      for (var wy = 0; wy < width; ++wy) {
        for (var wx = 0; wx < width; ++wx) {
          var index = (py + wy) * size + px + wx;
          if (pixels[index] < color) { // deeper cuts cover shallower ones
            pixels[index] = color;
          }
        }
      }
    }
  }

  var raw = [];
  for (var row = 0; row < size; ++row) {
    raw.push(0); // no filter
    for (var column = 0; column < size; ++column) {
      raw.push(pixels[row * size + column]);
    }
  }

  var png = [137, 80, 78, 71, 13, 10, 26, 10];
  appendChunk(png, "IHDR", uint32(size).concat(uint32(size), [8, 3, 0, 0, 0]));
  appendChunk(png, "PLTE", palette);
  appendChunk(png, "tRNS", [0]);
  appendChunk(png, "IDAT", compress(raw));
  appendChunk(png, "IEND", []);
  return png;
}

function uint32(value) {
  return [(value >>> 24) & 255, (value >>> 16) & 255, (value >>> 8) & 255, value & 255];
}

function appendChunk(png, type, data) {
  var bytes = [];
  for (var i = 0; i < 4; ++i) {
    bytes.push(type.charCodeAt(i));
  }
  bytes = bytes.concat(data);
  var crc = -1;
  for (var i = 0; i < bytes.length; ++i) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; ++bit) {
      crc = (crc >>> 1) ^ ((crc & 1) ? 0xEDB88320 : 0);
    }
  }
  var all = uint32(data.length).concat(bytes, uint32(~crc));
  for (var i = 0; i < all.length; ++i) {
    png.push(all[i]);
  }
}

/** zlib stream with fixed Huffman codes and run-length matches. Input bytes must be below 144. */
function compress(data) {
  var out = [0x78, 0x01];
  var current = 0;
  var used = 0;

  function writeBits(value, count) { // least significant bit first
    for (var i = 0; i < count; ++i) {
      current |= ((value >> i) & 1) << used;
      if (++used == 8) {
        out.push(current);
        current = 0;
        used = 0;
      }
    }
  }
  function writeCode(code, count) { // Huffman codes: most significant bit first
    for (var i = count - 1; i >= 0; --i) {
      writeBits((code >> i) & 1, 1);
    }
  }
  function writeRun(length) { // repeats the previous byte, length 3-258
    var symbol = 257;
    var base = 3;
    var extra = 0;
    if (length == 258) {
      symbol = 285;
      base = 258;
    } else {
      while (length >= base + (1 << extra)) {
        base += 1 << extra;
        ++symbol;
        extra = symbol < 265 ? 0 : Math.floor((symbol - 261) / 4);
      }
    }
    if (symbol < 280) {
      writeCode(symbol - 256, 7);
    } else {
      writeCode(0xC0 + symbol - 280, 8);
    }
    writeBits(length - base, extra);
    writeCode(0, 5); // distance 1
  }

  writeBits(1, 1); // last block
  writeBits(1, 2); // fixed Huffman codes
  var i = 0;
  while (i < data.length) {
    writeCode(0x30 + data[i], 8);
    var end = i + 1;
    while (end < data.length && data[end] == data[i]) {
      ++end;
    }
    var run = end - i - 1;
    while (run >= 3) {
      var length = Math.min(run, 258);
      writeRun(length);
      run -= length;
    }
    i = end - run;
  }
  writeCode(0, 7); // end of block
  if (used > 0) {
    writeBits(0, 8 - used);
  }

  var a = 1;
  var b = 0;
  for (var i = 0; i < data.length; ++i) {
    a = (a + data[i]) % 65521;
    b = (b + a) % 65521;
  }
  return out.concat([b >> 8, b & 255, a >> 8, a & 255]);
}

function toBase64(bytes) {
  var digits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  var result = [];
  for (var i = 0; i < bytes.length; i += 3) {
    var rest = bytes.length - i;
    var value = (bytes[i] << 16) | ((rest > 1 ? bytes[i + 1] : 0) << 8) | (rest > 2 ? bytes[i + 2] : 0);
    result.push(
      digits.charAt(value >> 18) +
      digits.charAt((value >> 12) & 63) +
      (rest > 1 ? digits.charAt((value >> 6) & 63) : "=") +
      (rest > 2 ? digits.charAt(value & 63) : "=")
    );
  }
  return result.join("");
}

/**
  Writes the specified block.
*/
function writeBlock() {
  if (getProperty("showSequenceNumbers")) {
    writeWords2("N" + sequenceNumber, arguments);
    sequenceNumber += getProperty("sequenceNumberIncrement");
  } else {
    writeWords(arguments);
  }
}

function formatComment(text) {
  // a line break would turn the rest of the comment into G-code
  return ";" + String(text).replace(/[\r\n]+/g, " ").replace(/[\(\)]/g, "");
}

/**
  Output a comment.
*/
function writeComment(text) {
  writeln(formatComment(text));
}

/** Aborts post processing. An open buffer would leave an empty .cnc file behind. */
function fail(message) {
  if (isRedirecting()) {
    closeRedirection();
  }
  error(message);
}

/**
  Writes a rapid move. Coordinates may be undefined if the axis does not move.
  The firmware keeps the last G0 feedrate, even from earlier jobs, so every G0 sets its own.
*/
function writeRapid(x, y, z, b, isParking) {
  writeBlock(
    gMotionModal.format(0),
    x === undefined ? "" : xOutput.format(x),
    y === undefined ? "" : yOutput.format(y),
    z === undefined ? "" : zOutput.format(z),
    b === undefined ? "" : bOutput.format(b),
    feedOutput.format(getProperty("rapidFeed"))
  );
  trackMove(x, y, z, b, 0, true, isParking);
}

function limitSpindleSpeed(speed) {
  return Math.max(cncModule.minSpeed, Math.min(cncModule.maxSpeed, speed));
}

/** Returns the value for M3 P. Rounding must not end up below the minimum speed. */
function getSpindlePower(speed) {
  return Math.max(
    Math.ceil(cncModule.minSpeed / cncModule.maxSpeed * 100),
    Math.round(limitSpindleSpeed(speed) / cncModule.maxSpeed * 100)
  );
}

/** Runs the spindle at the given speed. changeDwell: seconds to wait if it is already turning. */
function startSpindle(speed, changeDwell) {
  requestedSpeed = speed;
  var power = getSpindlePower(speed);
  if (power == spindlePower) {
    return;
  }
  var dwell = spindlePower > 0 ? changeDwell : 2; // 2 seconds to reach speed from standstill
  spindlePower = power;

  var limited = limitSpindleSpeed(speed);
  writeComment("Spindle at " + rpmFormat.format(limited) + " RPM" +
    (limited != speed ? ", requested " + rpmFormat.format(speed) + " RPM" : ""));
  writeBlock(mFormat.format(3), "P" + power); // the Artisan ignores M3 without a value
  if (dwell > 0) {
    writeBlock(gFormat.format(4), "S" + dwell);
    trackDwell(dwell);
  }
}

function stopSpindle() {
  writeBlock(mFormat.format(5));
  spindlePower = 0;
}

/** Describes everything that tells two tools apart. The number alone is not enough,
    all tools in the Snapmaker libraries have number 1. */
function getToolKey(tool) {
  return [
    tool.number, tool.type, xyzFormat.format(tool.diameter), xyzFormat.format(tool.cornerRadius),
    xyzFormat.format(toDeg(tool.taperAngle)), tool.numberOfFlutes, tool.description
  ].join("|");
}

function getToolName(tool) {
  return "T" + tool.number + " D" + xyzFormat.format(tool.diameter) + (tool.description ? " " + tool.description : "");
}

/** Setups with different origins see the model at a different place or in a different direction. */
function hasSameZeroPoint(a, b) {
  return Math.max(a.workOffset, 1) == Math.max(b.workOffset, 1) &&
    Vector.diff(a.getModelOrigin(), b.getModelOrigin()).length < 0.001 &&
    isSameDirection(a.getModelPlane().right, b.getModelPlane().right) &&
    isSameDirection(a.getModelPlane().forward, b.getModelPlane().forward);
}

/** Size of the stock around the rotation axis, as in the job header of Luban. */
function getStockDiameter() {
  var stock = getWorkpiece();
  return 2 * Math.max(Math.abs(stock.lower.x), Math.abs(stock.upper.x), Math.abs(stock.lower.z), Math.abs(stock.upper.z));
}

/**
  The machine has no tool center point control, it does not know where the rotation axis is.
  All positions are only right if the origin is on it.
*/
function checkOrigin() {
  var stock = getWorkpiece();
  if (getProperty("checkOrigin")) {
    if (stock.lower.x > -0.01 || stock.upper.x < 0.01 || stock.lower.z > -0.01 || stock.upper.z < 0.01) {
      fail("The origin must be on the rotation axis, but it is on the surface of the stock or outside of it. Move it to the center of the stock with Y along the rotation axis, or turn off the property checkOrigin.");
      return false;
    }
    var offset = Math.max(Math.abs(stock.lower.x + stock.upper.x), Math.abs(stock.lower.z + stock.upper.z)) / 2;
    if (offset > 1) {
      warning("The origin is " + xyzFormat.format(offset) + " mm away from the center of the stock. It must be on the rotation axis.");
    }
  }
  return true;
}

/** Rejects what the machine cannot do within one job before anything is written. */
function checkProgram() {
  if (!(getProperty("rapidFeed") > 0)) {
    fail("The property rapidFeed must be greater than 0, the firmware would use the feedrate of an earlier job.");
    return false;
  }
  if (!(getProperty("rotationClearance") >= 0)) {
    fail("The property rotationClearance must not be negative, the tool could hit the turning stock.");
    return false;
  }
  if (getNumberOfSections() == 0) {
    fail("The program contains no operations.");
    return false;
  }

  var first = getSection(0);
  for (var i = 0; i < getNumberOfSections(); ++i) {
    var section = getSection(i);
    var operation = "Operation '" + (section.hasParameter("operation-comment") ? section.getParameter("operation-comment") : i + 1) + "'";

    if (getToolKey(section.getTool()) != getToolKey(first.getTool())) {
      fail("Tool change is not supported. " + operation + " uses " + getToolName(section.getTool()) +
        ", but the program starts with " + getToolName(first.getTool()) + ". Post process the operations of each tool separately.");
      return false;
    }
    if (i > 0 && section.getForceToolChange()) {
      fail("Tool change is not supported. " + operation + " forces one. Post process the operations before and after it separately.");
      return false;
    }
    if (!section.getTool().clockwise) {
      fail(operation + " needs a counterclockwise spindle, the machine only turns clockwise.");
      return false;
    }
    if (!hasSameZeroPoint(section, first)) {
      fail("Only one zero point is supported. " + operation + " uses a different work offset or belongs to a setup with a different origin than the first operation. Post process each setup separately.");
      return false;
    }

    var speed = section.getTool().spindleRPM;
    if (speed <= 0) {
      fail(operation + " has no spindle speed, the tool would cut without turning.");
      return false;
    }
    if (limitSpindleSpeed(speed) != speed) {
      warning(operation + " asks for " + rpmFormat.format(speed) + " RPM, the spindle will run at " + rpmFormat.format(limitSpindleSpeed(speed)) + " RPM.");
    }
  }
  return true;
}

function onOpen() {
  machine = MACHINES[getProperty("machine")];
  if (!machine) {
    fail("Unknown machine '" + getProperty("machine") + "'.");
    return;
  }
  cncModule = machine.module;

  if (unit != MM) {
    fail(localize("Please select millimeters as unit when post processing. Inch mode is not supported."));
    return;
  }
  if (!checkProgram() || !checkOrigin()) {
    return;
  }

  var stock = getWorkpiece();
  stockRadius = Math.sqrt(
    Math.pow(Math.max(Math.abs(stock.lower.x), Math.abs(stock.upper.x)), 2) +
    Math.pow(Math.max(Math.abs(stock.lower.z), Math.abs(stock.upper.z)), 2)
  );

  // The rotary module turns the workpiece around Y. B is written with the opposite sign, see
  // toDegreesB(). With that, B90 turns the side of the stock facing X+ to the top as in Luban.
  machineConfiguration = new MachineConfiguration(createAxis({
    coordinate: 1,
    table: true,
    axis: [0, getProperty("reverseRotation") ? 1 : -1, 0],
    cyclic: true,
    preference: 1
  }));
  setMachineConfiguration(machineConfiguration);
  optimizeMachineAngles2(1); // the firmware knows no tool center point, so XYZ include the rotation

  if (!getProperty("separateWordsWithSpace")) {
    setWordSeparator("");
  }

  sequenceNumber = getProperty("sequenceNumberStart");

  // the job header is only known at the end, see onClose()
  redirectToBuffer();

  if (programName) {
    writeComment(programName);
  }
  if (programComment) {
    writeComment(programComment);
  }

  if (getProperty("writeMachine")) {
    writeComment("Machine: Snapmaker " + machine.name + ", " + cncModule.name);
  }

  // Spindle will be started in onSection() after positioning above start point

  writeBlock(gUnitModal.format(21)); // millimeters

  // absolute coordinates
  writeBlock(gAbsIncModal.format(90));

  // writeBlock(gFormat.format(92), xOutput.format(0), yOutput.format(0), zOutput.format(0));
  forceXYZ();

}

function onComment(message) {
  writeComment(message);
}

/** Force output of X, Y, Z, and B. */
function forceXYZ() {
  xOutput.reset();
  yOutput.reset();
  zOutput.reset();
  bOutput.reset();
}

/** Force output of X, Y, Z, B, and F on next output. */
function forceAny() {
  forceXYZ();
  feedOutput.reset();
}

/** Converts an angle of the post engine to the B value of the machine. */
function toDegreesB(angle) {
  return -toDeg(angle) + 0; // + 0 avoids -0
}

/** Height at which the workpiece can turn without touching the tool. */
function getSafeHeight() {
  return Math.max(stockRadius + getProperty("rotationClearance"), job.position.z === undefined ? 0 : job.position.z);
}

/** Sets the coordinate system of the operation and returns its B value, or undefined on error. */
function setWorkPlane() {
  if (currentSection.isMultiAxis()) {
    if (!currentSection.isOptimizedForMachine()) {
      fail("Multi-axis motion is not supported in this operation.");
      return undefined;
    }
    cancelTransformation();
    return toDegreesB(currentSection.getInitialToolAxisABC().y);
  }

  var workPlane = currentSection.workPlane;
  var abc;
  try {
    abc = machineConfiguration.getPreferredABC(machineConfiguration.getABC(workPlane));
  } catch (e) {
    abc = undefined;
  }
  if (!abc || !isSameDirection(machineConfiguration.getDirection(abc), workPlane.forward)) {
    fail(localize("Tool orientation is not supported.") + " The rotary module only turns around Y.");
    return undefined;
  }
  setRotation(machineConfiguration.getRemainingOrientation(abc, workPlane));
  return toDegreesB(abc.y);
}

function onSection() {

  writeln("");

  if (hasParameter("operation-comment")) {
    var comment = getParameter("operation-comment");
    if (comment) {
      writeComment(comment);
    }
  }

  // tool change not supported, see checkProgram()

  forceXYZ();

  var b = setWorkPlane();
  if (b === undefined) {
    return;
  }

  // coolant not supported

  forceAny();

  var initialPosition = getFramePosition(currentSection.getInitialPosition());

  // Never move sideways and up or down at the same time: raise Z first, lower it last.
  // At the start the tool may still touch the stock, so Z always comes first there.
  // That move starts at X0 Y0, which is not part of the frame.
  var isFirst = job.position.z === undefined;
  var turns = isFirst || positionUnknown || abcFormat.areDifferent(b, job.position.b);
  positionUnknown = false;
  writeBlock(gAbsIncModal.format(90));
  if (turns) {
    // the edges of the stock can reach higher than the retract height of the operations
    writeRapid(undefined, undefined, Math.max(getSafeHeight(), initialPosition.z), undefined, isFirst);
    writeRapid(undefined, undefined, undefined, b);
  } else if (job.position.z < initialPosition.z) {
    writeRapid(undefined, undefined, initialPosition.z);
  }
  writeRapid(initialPosition.x, initialPosition.y, undefined);
  if (job.position.z > initialPosition.z) {
    writeRapid(undefined, undefined, initialPosition.z);
  }

  // Start the spindle above the start point, or change its speed. Some drilling cycles
  // begin slower than the speed of the tool.
  startSpindle(currentSection.getInitialSpindleSpeed() || tool.spindleRPM, 1);
}

function onDwell(seconds) {
  if (seconds > 99999.999) {
    warning(localize("Dwelling time is out of range."));
  }
  seconds = clamp(0.001, seconds, 99999.999);
  writeBlock(gFormat.format(4), "S" + secFormat.format(seconds)); // S = seconds, P would be milliseconds
  trackDwell(seconds);
}

/** Some drilling cycles change the speed within the operation. */
function onSpindleSpeed(spindleSpeed) {
  startSpindle(spindleSpeed, 0);
}

/** Manual NC "Pass through". Moves in it are not part of the frame and the time estimate. */
function onPassThrough(text) {
  var commands = String(text).split(",");
  for (var i = 0; i < commands.length; ++i) {
    writeBlock(commands[i]);
  }
  // the code may have changed all of this
  gAbsIncModal.reset();
  writeBlock(gAbsIncModal.format(90));
  spindlePower = 0; // the next operation sets the speed again
  positionUnknown = true;
}

var pendingRadiusCompensation = -1;

function onRadiusCompensation() {
  pendingRadiusCompensation = radiusCompensation;
}

function onRapid(_x, _y, _z) {
  if (pendingRadiusCompensation >= 0) {
    fail(localize("Radius compensation mode cannot be changed at rapid traversal."));
    return;
  }
  writeRapid(_x, _y, _z);
  feedOutput.reset();
}

function onLinear(_x, _y, _z, feed) {
  // at least one axis is required
  if (pendingRadiusCompensation >= 0) {
    // ensure that we end at desired position when compensation is turned off
    xOutput.reset();
    yOutput.reset();
  }
  var x = xOutput.format(_x);
  var y = yOutput.format(_y);
  var z = zOutput.format(_z);
  var f = feedOutput.format(feed);
  if (x || y || z) {
    if (pendingRadiusCompensation >= 0) {
      fail(localize("Radius compensation mode is not supported."));
      return;
    } else {
      writeBlock(gMotionModal.format(1), x, y, z, f);
      trackMove(_x, _y, _z, undefined, feed, false);
      job.maxFeed = Math.max(job.maxFeed, feed);
    }
  } else if (f) {
    if (getNextRecord().isMotion()) { // try not to output feed without motion
      feedOutput.reset(); // force feed on next line
    } else {
      writeBlock(gMotionModal.format(1), f);
    }
  }
}

/**
  Returns the F value that moves the tool along the workpiece at the given feedrate.
  The firmware divides sqrt(x^2 + y^2 + z^2 + b^2) by F and counts degrees like millimeters. With an
  unchanged F the tool would be too slow close to the axis and too fast far away from it.
*/
function getMachineFeed(x, y, z, b, feed) {
  var from = job.position;
  var db = b - from.b;
  if (!abcFormat.isSignificant(db)) {
    return feed;
  }

  // length of the path on the workpiece, which is curved while B turns
  var direction = getProperty("reverseRotation") ? -1 : 1;
  var steps = Math.max(1, Math.ceil(Math.abs(db) / 3));
  var length = 0;
  var last;
  for (var i = 0; i <= steps; ++i) {
    var t = i / steps;
    var angle = toRad(direction * (from.b + db * t));
    var px = from.x + (x - from.x) * t;
    var pz = from.z + (z - from.z) * t;
    var point = new Vector(
      px * Math.cos(angle) + pz * Math.sin(angle),
      from.y + (y - from.y) * t,
      pz * Math.cos(angle) - px * Math.sin(angle)
    );
    if (last) {
      length += Vector.diff(point, last).length;
    }
    last = point;
  }

  var distance = Math.sqrt(
    Math.pow(x - from.x, 2) + Math.pow(y - from.y, 2) + Math.pow(z - from.z, 2) + db * db
  );
  var minutes = Math.max(length / feed, Math.abs(db) / MAX_FEED_B);
  return distance / minutes;
}

function onRapid5D(_x, _y, _z, _a, _b, _c) {
  if (pendingRadiusCompensation >= 0) {
    fail(localize("Radius compensation mode cannot be changed at rapid traversal."));
    return;
  }
  writeRapid(_x, _y, _z, toDegreesB(_b));
  feedOutput.reset();
}

function onLinear5D(_x, _y, _z, _a, _b, _c, feed) {
  if (pendingRadiusCompensation >= 0) {
    fail(localize("Radius compensation cannot be activated/deactivated for 5-axis move."));
    return;
  }
  var b = toDegreesB(_b);
  var machineFeed = getMachineFeed(_x, _y, _z, b, feed);
  writeBlock(
    gMotionModal.format(1),
    xOutput.format(_x), yOutput.format(_y), zOutput.format(_z), bOutput.format(b),
    feedOutput.format(machineFeed)
  );
  trackMove(_x, _y, _z, b, machineFeed, false);
  job.maxFeed = Math.max(job.maxFeed, feed);
}

function onCircular(clockwise, cx, cy, cz, x, y, z, feed) {
  // one of X/Y and I/J are required and likewise

  if (pendingRadiusCompensation >= 0) {
    fail(localize("Radius compensation cannot be activated/deactivated for a circular move."));
    return;
  }

  var start = getCurrentPosition();

  if (isFullCircle()) {
    if (isHelical()) {
      linearize(tolerance);
      return;
    }
    switch (getCircularPlane()) {
    case PLANE_XY:
      writeBlock(gMotionModal.format(clockwise ? 2 : 3), xOutput.format(x), iOutput.format(cx - start.x, 0), jOutput.format(cy - start.y, 0), feedOutput.format(feed));
      break;
    /*
    case PLANE_ZX:
      writeBlock(gPlaneModal.format(18), gMotionModal.format(clockwise ? 2 : 3), zOutput.format(z), iOutput.format(cx - start.x, 0), kOutput.format(cz - start.z, 0), feedOutput.format(feed));
      break;
    case PLANE_YZ:
      writeBlock(gPlaneModal.format(19), gMotionModal.format(clockwise ? 2 : 3), yOutput.format(y), jOutput.format(cy - start.y, 0), kOutput.format(cz - start.z, 0), feedOutput.format(feed));
      break;
    */
    default:
      linearize(tolerance);
    }
  } else {
    switch (getCircularPlane()) {
    case PLANE_XY:
      writeBlock(gMotionModal.format(clockwise ? 2 : 3), xOutput.format(x), yOutput.format(y), zOutput.format(z), iOutput.format(cx - start.x, 0), jOutput.format(cy - start.y, 0), feedOutput.format(feed));
      break;
    /*
    case PLANE_ZX:
      writeBlock(gPlaneModal.format(18), gMotionModal.format(clockwise ? 2 : 3), xOutput.format(x), yOutput.format(y), zOutput.format(z), iOutput.format(cx - start.x, 0), kOutput.format(cz - start.z, 0), feedOutput.format(feed));
      break;
    case PLANE_YZ:
      writeBlock(gPlaneModal.format(19), gMotionModal.format(clockwise ? 2 : 3), xOutput.format(x), yOutput.format(y), zOutput.format(z), jOutput.format(cy - start.y, 0), kOutput.format(cz - start.z, 0), feedOutput.format(feed));
      break;
    */
    default:
      linearize(tolerance);
    }
  }
}

function onCommand(command) {
  switch (command) {
  case COMMAND_START_SPINDLE:
  case COMMAND_SPINDLE_CLOCKWISE:
    startSpindle(requestedSpeed, 0);
    return;
  case COMMAND_STOP_SPINDLE:
    stopSpindle();
    return;
  case COMMAND_LOCK_MULTI_AXIS:
    return;
  case COMMAND_UNLOCK_MULTI_AXIS:
    return;
  case COMMAND_BREAK_CONTROL:
    return;
  case COMMAND_TOOL_MEASURE:
    return;
  case COMMAND_STOP:
    fail("Manual NC 'Stop' is not supported, the firmware ignores M0 and would keep running. Post process the operations before and after the stop separately.");
    return;
  }
  fail(localize("Unsupported command") + ": " + getCommandStringId(command));
}

function onSectionEnd() {
  forceAny();
}

/** Raises Z, stops the spindle, turns B back to 0 and moves to the park position. */
function onClose() {
  var park = getProperty("parkPosition");
  // These are work coordinates. The software endstops of the firmware end the moves at the
  // limits of the machine.
  var parkHeight = 400;
  var parkFront = 400;

  // After custom code the tool may already be higher than the safe height, so moving there
  // could lower it.
  writeComment("Retracting to safety height");
  writeRapid(undefined, undefined, positionUnknown ? parkHeight : getSafeHeight(), undefined, true);

  writeComment("Stopping spindle");
  stopSpindle();

  if (park == "front") {
    writeComment("Moving Z to the top");
    writeRapid(undefined, undefined, parkHeight, undefined, true);
  }
  writeComment("Turning the workpiece back to B0");
  bOutput.reset();
  writeRapid(undefined, undefined, undefined, 0, true);

  if (park == "front") {
    writeComment("Moving the workpiece to the front");
    writeRapid(0, undefined, undefined, undefined, true);
    writeRapid(undefined, parkFront, undefined, undefined, true);
  } else if (park == "origin") {
    writeComment("Moving to X0 Y0");
    writeRapid(0, 0, undefined, undefined, true);
  }

  // Job header first, then the buffered program
  var program = getRedirectionBuffer(); // closing the redirection clears the buffer
  closeRedirection();
  if (getProperty("writeHeader")) {
    writeJobHeader(program.split("\n").length - 1);
  }
  write(program);
}
