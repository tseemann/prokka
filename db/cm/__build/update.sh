#!/usr/bin/env bash
# Build domain-specific Rfam covariance models using the official Rfam/rfam-taxonomy
# domain lists (https://github.com/Rfam/rfam-taxonomy, see issue #622).
set -euo pipefail

rfamversion=15.2

if [ ! -f Rfam.cm ]; then
    curl -fsSL -O "https://ftp.ebi.ac.uk/pub/databases/Rfam/${rfamversion}/Rfam.cm.gz"
    gunzip Rfam.cm.gz
fi

for tax in archaea bacteria viruses; do
    curl -fsSL -o "${tax}.csv" \
        "https://raw.githubusercontent.com/Rfam/rfam-taxonomy/v${rfamversion}/domains/${tax}.csv"

    python3 - "${tax}.csv" "Rfam_${tax}_${rfamversion}.txt" "${tax}.acc" <<'EOF'
import csv, sys

csv_in, txt_out, acc_out = sys.argv[1:4]
with open(csv_in, newline="", encoding="utf-8") as fin, \
     open(txt_out, "w", encoding="utf-8") as fout, \
     open(acc_out, "w", encoding="utf-8") as facc:
    for row in csv.DictReader(fin):
        acc = row["Family"].strip()
        desc = row["Description"].strip()
        rtype = row["RNA type"].strip()
        # Exclude rRNA, tRNA, and tmRNA (predicted by Barrnap/RNAmmer/Aragorn)
        if "rRNA" in rtype or "tRNA" in rtype or "transfer-messenger RNA" in desc:
            continue
        fout.write(f"{acc}\t{rtype}\t{desc}\n")
        facc.write(f"{acc}\n")
EOF

    cmfetch -o "Rfam_${tax}.cm" -f Rfam.cm "${tax}.acc"
    cmconvert -b -o "${tax}" "Rfam_${tax}.cm"
    rm -f "${tax}.csv" "${tax}.acc" "Rfam_${tax}.cm"
done

mv archaea ../Archaea
mv bacteria ../Bacteria
mv viruses ../Viruses
