const { renderLatexPdf } = await import(`${process.argv[2]}/orchestrator/src/server/services/resume-renderer/latex.ts`);
const text = "Plain <b>bold <i>both</i></b> <i>italic</i> a_b & c | ~^\\ é ł “q” … € ✓";
const entry = { title: text, subtitle: text, secondarySubtitle: text, date: "2020 - 2021", bullets: [text], url: "https://example.org/a_b#c" };
const networks = ["linkedin","github","facebook","instagram","youtube","medium","dev","stackoverflow","gitlab","dribbble","behance","discord","reddit","twitch","tiktok","skype","whatsapp","telegram","pinterest","other"];
const document = {
  name: text, headline: text, location: text, summary: text,
  contactItems: [{ text: "1", kind: "phone" }, { text: "a@b.c", kind: "email" }, { text: "w", kind: "website", url: "https://example.org" }],
  profileItems: networks.map((network) => ({ network, url: "https://example.org" })),
  customFieldItems: [{ title: text, text }],
  experience: [entry], education: [entry], projects: [entry], awards: [entry], certifications: [entry], publications: [entry], volunteer: [entry], references: [entry],
  skillGroups: [{ name: text, keywords: [text] }],
  languages: [{ language: text, fluency: text, level: 3 }],
  interests: [{ name: text, keywords: [text] }],
};
for (const paperSize of ["auto", "a4", "letter"])
  await renderLatexPdf({ document, outputPath: `${process.argv[3]}/${paperSize}.pdf`, jobId: paperSize, paperSize });
