import { GROUPS, noteName, type Tuning } from "./tunings.ts";

const element = <K extends keyof HTMLElementTagNameMap>(tag: K, className = "", text = ""): HTMLElementTagNameMap[K] => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text) node.textContent = text;
  return node;
};

const notesOf = (tuning: Tuning): HTMLElement => {
  const row = element("span", "notes");
  if (tuning.notes.length === 0) row.append(element("span", "any", tuning.note ?? ""));
  for (const midi of tuning.notes) row.append(element("span", "note", noteName(midi, tuning.flats)));
  return row;
};

// A button showing the chosen tuning and its strings, which opens a sheet of every tuning, grouped, each with its notes.
export const createPicker = (button: HTMLButtonElement, sheet: HTMLElement, chosen: Tuning, onChoose: (tuning: Tuning) => void) => {
  const list = sheet.querySelector<HTMLElement>(".list")!;
  const rows = new Map<string, HTMLButtonElement>();
  for (const group of GROUPS) {
    list.append(element("h2", "", group.label));
    for (const tuning of group.tunings) {
      const row = element("button", "row");
      row.type = "button";
      const label = element("span", "label");
      label.append(element("span", "name", tuning.name));
      if (tuning.note && tuning.notes.length > 0) label.append(element("span", "hint", tuning.note));
      row.append(label, notesOf(tuning));
      row.addEventListener("click", () => {
        choose(tuning);
        close();
      });
      rows.set(tuning.id, row);
      list.append(row);
    }
  }

  const choose = (tuning: Tuning) => {
    chosen = tuning;
    for (const [id, row] of rows) row.setAttribute("aria-current", String(id === tuning.id));
    button.replaceChildren(element("span", "name", tuning.name), notesOf(tuning), element("span", "chevron"));
    button.setAttribute("aria-label", `Tuning: ${tuning.name}. Change tuning`);
    onChoose(tuning);
  };
  const open = () => {
    sheet.hidden = false;
    button.setAttribute("aria-expanded", "true");
    const current = rows.get(chosen.id)!;
    current.scrollIntoView({ block: "center" });
    current.focus();
  };
  const close = () => {
    if (sheet.hidden) return;
    sheet.hidden = true;
    button.setAttribute("aria-expanded", "false");
    button.focus();
  };

  button.addEventListener("click", () => (sheet.hidden ? open() : close()));
  sheet.addEventListener("click", (event) => {
    if (event.target === sheet) close();
  });
  sheet.querySelector(".close")!.addEventListener("click", close);
  document.addEventListener("keydown", (event) => {
    if (sheet.hidden) return;
    if (event.key === "Escape") close();
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      const all = [...rows.values()];
      const at = all.indexOf(document.activeElement as HTMLButtonElement);
      all[Math.max(0, Math.min(all.length - 1, at + (event.key === "ArrowDown" ? 1 : -1)))].focus();
    }
  });
  choose(chosen);
};
