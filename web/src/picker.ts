import { GROUPS, noteName, type Tuning } from "./tunings.ts";

const element = <K extends keyof HTMLElementTagNameMap>(tag: K, className = "", text = "") => {
  const node = document.createElement(tag);
  node.className = className;
  node.textContent = text;
  return node;
};

const notesOf = (tuning: Tuning) => {
  const notes = element("span", "notes");
  if (tuning.notes.length === 0) notes.append(element("span", "any", tuning.note));
  for (const midi of tuning.notes) notes.append(element("span", "note", noteName(midi, tuning.flats)));
  return notes;
};

const rowOf = (tuning: Tuning) => {
  const row = element("button", "row");
  const label = element("span", "label");
  row.type = "button";
  label.append(element("span", "name", tuning.name));
  if (tuning.note && tuning.notes.length > 0) label.append(element("span", "hint", tuning.note));
  row.append(label, notesOf(tuning));
  return row;
};

export const createPicker = (button: HTMLButtonElement, sheet: HTMLElement, initial: Tuning, onChoose: (tuning: Tuning) => void) => {
  const list = sheet.querySelector(".list")!;
  const rows = new Map<Tuning, HTMLButtonElement>();
  let chosen = initial;

  const choose = (tuning: Tuning) => {
    chosen = tuning;
    rows.forEach((row, each) => row.setAttribute("aria-current", String(each === tuning)));
    button.replaceChildren(element("span", "name", tuning.name), notesOf(tuning), element("span", "chevron"));
    button.setAttribute("aria-label", `Tuning: ${tuning.name}. Change tuning`);
    onChoose(tuning);
  };

  const open = () => {
    sheet.hidden = false;
    button.setAttribute("aria-expanded", "true");
    const row = rows.get(chosen)!;
    row.scrollIntoView({ block: "center" });
    row.focus();
  };

  const close = () => {
    if (sheet.hidden) return;
    sheet.hidden = true;
    button.setAttribute("aria-expanded", "false");
    button.focus();
  };

  const step = (by: number) => {
    const all = [...rows.values()];
    const at = all.indexOf(document.activeElement as HTMLButtonElement);
    all[Math.max(0, Math.min(all.length - 1, at + by))].focus();
  };

  for (const group of GROUPS) {
    list.append(element("h2", "", group.label));
    for (const tuning of group.tunings) {
      const row = rowOf(tuning);
      row.addEventListener("click", () => {
        choose(tuning);
        close();
      });
      rows.set(tuning, row);
      list.append(row);
    }
  }

  button.addEventListener("click", () => (sheet.hidden ? open() : close()));
  sheet.querySelector(".close")!.addEventListener("click", close);
  sheet.addEventListener("click", (event) => event.target === sheet && close());
  document.addEventListener("keydown", (event) => {
    if (sheet.hidden) return;
    if (event.key === "Escape") close();
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      step(event.key === "ArrowDown" ? 1 : -1);
    }
  });

  choose(chosen);
};
