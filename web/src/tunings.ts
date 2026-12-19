export type Tuning = { id: string; name: string; notes: number[]; flats?: boolean; note?: string };
export type Group = { label: string; tunings: Tuning[] };

export const GROUPS: Group[] = [
  { label: "Any note", tunings: [{ id: "chromatic", name: "Chromatic", notes: [], note: "play anything" }] },
  {
    label: "Standard and lowered",
    tunings: [
      { id: "standard", name: "Standard", notes: [40, 45, 50, 55, 59, 64] },
      { id: "half-down", name: "Half step down", notes: [39, 44, 49, 54, 58, 63], flats: true },
      { id: "whole-down", name: "D standard", notes: [38, 43, 48, 53, 57, 62] },
      { id: "c-standard", name: "C standard", notes: [36, 41, 46, 51, 55, 60], flats: true },
    ],
  },
  {
    label: "Drop",
    tunings: [
      { id: "drop-d", name: "Drop D", notes: [38, 45, 50, 55, 59, 64] },
      { id: "double-drop-d", name: "Double drop D", notes: [38, 45, 50, 55, 59, 62] },
      { id: "drop-c-sharp", name: "Drop C♯", notes: [37, 44, 49, 54, 58, 63] },
      { id: "drop-c", name: "Drop C", notes: [36, 43, 48, 53, 57, 62] },
      { id: "drop-b", name: "Drop B", notes: [35, 42, 47, 52, 56, 61] },
    ],
  },
  {
    label: "Midwest emo and math rock",
    tunings: [
      { id: "facgce", name: "FACGCE", notes: [41, 45, 48, 55, 60, 64], note: "American Football" },
      { id: "facgbe", name: "FACGBE", notes: [41, 45, 48, 55, 59, 64] },
      { id: "open-c", name: "Open C", notes: [36, 43, 48, 55, 60, 64] },
      { id: "dadgad", name: "DADGAD", notes: [38, 45, 50, 55, 57, 62] },
    ],
  },
  {
    label: "Open",
    tunings: [
      { id: "open-d", name: "Open D", notes: [38, 45, 50, 54, 57, 62] },
      { id: "open-e", name: "Open E", notes: [40, 47, 52, 56, 59, 64] },
      { id: "open-g", name: "Open G", notes: [38, 43, 50, 55, 59, 62] },
      { id: "open-a", name: "Open A", notes: [40, 45, 52, 57, 61, 64] },
      { id: "open-f", name: "Open F", notes: [36, 41, 48, 53, 57, 65] },
    ],
  },
  {
    label: "Other instruments",
    tunings: [
      { id: "seven-string", name: "7-string", notes: [35, 40, 45, 50, 55, 59, 64] },
      { id: "bass", name: "Bass", notes: [28, 33, 38, 43] },
      { id: "ukulele", name: "Ukulele", notes: [67, 60, 64, 69] },
    ],
  },
];

const SHARP = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"];
const FLAT = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"];
export const noteName = (midi: number, flats = false) => (flats ? FLAT : SHARP)[midi % 12];
export const octaveOf = (midi: number) => Math.floor(midi / 12) - 1;

const TUNINGS = new Map(GROUPS.flatMap((group) => group.tunings).map((tuning) => [tuning.id, tuning]));
export const tuningById = (id: string | null) => TUNINGS.get(id ?? "") ?? TUNINGS.get("chromatic")!;
