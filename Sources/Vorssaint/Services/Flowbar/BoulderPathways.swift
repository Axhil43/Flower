// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Flowbar 2 / Vorssaint

import Foundation

/// A biochemical pathway, step by step.
struct BoulderPathway: Identifiable {
    struct Step {
        let from: String
        let enzyme: String
        let to: String
        /// What it costs or gives, such as "+ NADH".
        let changes: [String]
        /// True when it runs one way only in the cell.
        let isOneWay: Bool
        let note: String

        init(_ from: String, _ enzyme: String, _ to: String, _ changes: [String] = [], oneWay: Bool = false, _ note: String = "") {
            self.from = from
            self.enzyme = enzyme
            self.to = to
            self.changes = changes
            self.isOneWay = oneWay
            self.note = note
        }
    }

    let name: String
    let group: String
    let place: String
    let idea: String
    let total: String
    let control: String
    let link: String
    let steps: [Step]

    var id: String { name }

    static let groups = ["Energy from sugar", "Making and storing sugar", "Fats", "Nitrogen", "Photosynthesis"]

    /// The pathway as plain text, for a note or a question to an AI.
    var text: String {
        let lines = steps.enumerated().map { index, step in
            let extras = step.changes.isEmpty ? "" : " (" + step.changes.joined(separator: ", ") + ")"
            return "\(index + 1). \(step.from) \(step.isOneWay ? "→" : "⇌") \(step.to). \(step.enzyme)\(extras)"
        }
        return "\(name), \(place)\n\(idea)\n\n" + lines.joined(separator: "\n") + "\n\nTotal: \(total)\nControl: \(control)\nWhy it matters: \(link)"
    }

    static let all: [BoulderPathway] = [
        glycolysis, fermentation, citricAcidCycle, electronTransportChain, pentosePhosphatePathway,
        galactoseLeloirPathway, gluconeogenesis, glycogenSynthesis, glycogenBreakdown, betaOxidation,
        fattyAcidSynthesis, ureaCycle, lightReactions, calvinCycle
    ]

    private static let glycolysis = BoulderPathway(
        name: "Glycolysis", group: "Energy from sugar", place: "Cytosol",
        idea: "Splits one glucose into two pyruvates and makes a little ATP without oxygen.",
        total: "Per glucose: 2 ATP net (4 made, 2 spent), 2 NADH, 2 pyruvate. Steps 6 to 10 happen twice.",
        control: "PFK-1 is the main control: AMP and fructose 2,6-bisphosphate speed it up, ATP and citrate slow it down. Hexokinase and pyruvate kinase are the other two.",
        link: "Red blood cells have no mitochondria, so they live on glycolysis alone.",
        steps: [
            Step("Glucose", "Hexokinase", "Glucose 6-phosphate", ["− ATP"], oneWay: true, "Glucokinase does this in the liver. The phosphate traps glucose in the cell."),
            Step("Glucose 6-phosphate", "Phosphoglucose isomerase", "Fructose 6-phosphate"),
            Step("Fructose 6-phosphate", "Phosphofructokinase-1", "Fructose 1,6-bisphosphate", ["− ATP"], oneWay: true, "The committed step and the main control."),
            Step("Fructose 1,6-bisphosphate", "Aldolase", "Glyceraldehyde 3-phosphate + DHAP", [], "Six carbons become three and three."),
            Step("DHAP", "Triose phosphate isomerase", "Glyceraldehyde 3-phosphate"),
            Step("Glyceraldehyde 3-phosphate", "Glyceraldehyde 3-phosphate dehydrogenase", "1,3-Bisphosphoglycerate", ["+ NADH"]),
            Step("1,3-Bisphosphoglycerate", "Phosphoglycerate kinase", "3-Phosphoglycerate", ["+ ATP"]),
            Step("3-Phosphoglycerate", "Phosphoglycerate mutase", "2-Phosphoglycerate"),
            Step("2-Phosphoglycerate", "Enolase", "Phosphoenolpyruvate", ["+ H₂O"], "Fluoride blocks it."),
            Step("Phosphoenolpyruvate", "Pyruvate kinase", "Pyruvate", ["+ ATP"], oneWay: true)
        ]
    )

    private static let fermentation = BoulderPathway(
        name: "Fermentation", group: "Energy from sugar", place: "Cytosol",
        idea: "Turns NADH back into NAD⁺, so glycolysis can go on without oxygen.",
        total: "No extra ATP. It gives back the 2 NAD⁺ that glycolysis used.",
        control: "It runs when NADH builds up, as in a muscle that works harder than its oxygen allows.",
        link: "Yeast makes bread rise and beer alcoholic this way.",
        steps: [
            Step("Pyruvate", "Lactate dehydrogenase", "Lactate", ["− NADH"], "In muscle and red blood cells."),
            Step("Pyruvate", "Pyruvate decarboxylase", "Acetaldehyde", ["+ CO₂"], oneWay: true, "In yeast. Needs thiamine (vitamin B1)."),
            Step("Acetaldehyde", "Alcohol dehydrogenase", "Ethanol", ["− NADH"], "In yeast.")
        ]
    )

    private static let citricAcidCycle = BoulderPathway(
        name: "Citric acid cycle", group: "Energy from sugar", place: "Mitochondrial matrix",
        idea: "Burns the two carbons of acetyl-CoA to CO₂ and loads the electrons onto NADH and FADH₂.",
        total: "Per acetyl-CoA: 3 NADH, 1 FADH₂, 1 GTP (or ATP), 2 CO₂. The step from pyruvate adds 1 NADH and 1 CO₂.",
        control: "Isocitrate dehydrogenase and α-ketoglutarate dehydrogenase: ADP and Ca²⁺ speed them up, NADH slows them down.",
        link: "Also called the Krebs or TCA cycle. Its parts are used to build amino acids, heme and glucose.",
        steps: [
            Step("Pyruvate", "Pyruvate dehydrogenase complex", "Acetyl-CoA", ["+ NADH", "+ CO₂"], oneWay: true, "The bridge from glycolysis, not part of the cycle."),
            Step("Oxaloacetate + acetyl-CoA", "Citrate synthase", "Citrate", ["− H₂O"], oneWay: true),
            Step("Citrate", "Aconitase", "Isocitrate"),
            Step("Isocitrate", "Isocitrate dehydrogenase", "α-Ketoglutarate", ["+ NADH", "+ CO₂"], oneWay: true, "The main control."),
            Step("α-Ketoglutarate", "α-Ketoglutarate dehydrogenase complex", "Succinyl-CoA", ["+ NADH", "+ CO₂"], oneWay: true),
            Step("Succinyl-CoA", "Succinyl-CoA synthetase", "Succinate", ["+ GTP"]),
            Step("Succinate", "Succinate dehydrogenase", "Fumarate", ["+ FADH₂"], "Sits in the inner membrane. It is also Complex II."),
            Step("Fumarate", "Fumarase", "Malate", ["− H₂O"]),
            Step("Malate", "Malate dehydrogenase", "Oxaloacetate", ["+ NADH"], "Ready for the next acetyl-CoA.")
        ]
    )

    private static let electronTransportChain = BoulderPathway(
        name: "Electron transport chain", group: "Energy from sugar", place: "Inner mitochondrial membrane",
        idea: "Passes electrons down to oxygen, pumps protons out, and lets them flow back through ATP synthase.",
        total: "About 2.5 ATP per NADH and 1.5 per FADH₂, so roughly 30 to 32 ATP per glucose. Older books say 36 to 38.",
        control: "ADP sets the pace: without ADP, protons cannot flow back and the chain slows.",
        link: "Cyanide and carbon monoxide stop Complex IV, which is why they kill quickly.",
        steps: [
            Step("NADH", "Complex I (NADH dehydrogenase)", "Ubiquinol (QH₂)", ["4 H⁺ pumped"], oneWay: true, "Rotenone blocks it."),
            Step("Succinate", "Complex II (succinate dehydrogenase)", "Ubiquinol (QH₂)", ["no H⁺ pumped"], "Brings in the electrons of FADH₂."),
            Step("Ubiquinol (QH₂)", "Complex III (cytochrome bc₁)", "Reduced cytochrome c", ["4 H⁺ moved"], oneWay: true, "Antimycin A blocks it."),
            Step("Cytochrome c + ½ O₂", "Complex IV (cytochrome c oxidase)", "H₂O", ["2 H⁺ pumped"], oneWay: true, "Oxygen takes the electrons at the end."),
            Step("ADP + phosphate", "ATP synthase", "ATP", ["about 4 H⁺ per ATP"], "Turns like a motor. The count includes bringing in phosphate. Oligomycin blocks it.")
        ]
    )

    private static let pentosePhosphatePathway = BoulderPathway(
        name: "Pentose phosphate pathway", group: "Energy from sugar", place: "Cytosol",
        idea: "A side road from glucose that makes NADPH for building and defense, and ribose for DNA and RNA.",
        total: "Per glucose 6-phosphate: 2 NADPH, 1 CO₂ and 1 ribulose 5-phosphate.",
        control: "Glucose 6-phosphate dehydrogenase: NADP⁺ speeds it up, NADPH slows it down.",
        link: "People with G6PD deficiency make too little NADPH in red cells, which can break under some medicines or fava beans.",
        steps: [
            Step("Glucose 6-phosphate", "Glucose 6-phosphate dehydrogenase", "6-Phosphogluconolactone", ["+ NADPH"], oneWay: true, "The committed step."),
            Step("6-Phosphogluconolactone", "Lactonase", "6-Phosphogluconate", ["− H₂O"], oneWay: true),
            Step("6-Phosphogluconate", "6-Phosphogluconate dehydrogenase", "Ribulose 5-phosphate", ["+ NADPH", "+ CO₂"], oneWay: true),
            Step("Ribulose 5-phosphate", "Ribose 5-phosphate isomerase", "Ribose 5-phosphate", [], "For nucleotides. An epimerase makes xylulose 5-phosphate instead."),
            Step("Ribose 5-P + xylulose 5-P", "Transketolase and transaldolase", "Fructose 6-P + glyceraldehyde 3-P", [], "Back into glycolysis. Transketolase needs thiamine.")
        ]
    )

    private static let galactoseLeloirPathway = BoulderPathway(
        name: "Galactose (Leloir) pathway", group: "Energy from sugar", place: "Cytosol, mostly in the liver",
        idea: "Turns galactose, half of milk sugar, into glucose that the cell can use.",
        total: "Galactose + ATP becomes glucose 6-phosphate + ADP. UDP-glucose is used and made again.",
        control: "Mostly by how much galactose arrives.",
        link: "Without working GALT, galactose 1-phosphate builds up: classic galactosemia, found by newborn screening. Without GALK, galactitol builds up and clouds the lens of the eye.",
        steps: [
            Step("β-D-Galactose", "Galactose mutarotase (GALM)", "α-D-Galactose"),
            Step("α-D-Galactose", "Galactokinase (GALK1)", "Galactose 1-phosphate", ["− ATP"], oneWay: true),
            Step("Galactose 1-P + UDP-glucose", "Galactose 1-phosphate uridylyltransferase (GALT)", "Glucose 1-P + UDP-galactose"),
            Step("UDP-galactose", "UDP-galactose 4-epimerase (GALE)", "UDP-glucose", [], "Keeps its NAD⁺ bound. Runs both ways."),
            Step("Glucose 1-phosphate", "Phosphoglucomutase", "Glucose 6-phosphate", [], "Into glycolysis.")
        ]
    )

    private static let gluconeogenesis = BoulderPathway(
        name: "Gluconeogenesis", group: "Making and storing sugar", place: "Liver and kidney: mitochondria, cytosol, ER",
        idea: "Makes new glucose from lactate, amino acids and glycerol while you fast.",
        total: "Per glucose: 4 ATP, 2 GTP and 2 NADH spent, from 2 pyruvate.",
        control: "Fructose 1,6-bisphosphatase: AMP and fructose 2,6-bisphosphate slow it down. Acetyl-CoA switches pyruvate carboxylase on.",
        link: "It goes around the three one-way steps of glycolysis with four enzymes of its own.",
        steps: [
            Step("Pyruvate", "Pyruvate carboxylase", "Oxaloacetate", ["− ATP", "− HCO₃⁻"], oneWay: true, "In mitochondria. Needs biotin."),
            Step("Oxaloacetate", "PEP carboxykinase", "Phosphoenolpyruvate", ["− GTP", "+ CO₂"], oneWay: true),
            Step("Phosphoenolpyruvate", "Glycolysis enzymes, backwards", "Fructose 1,6-bisphosphate", ["− ATP", "− NADH"], "Twice for each glucose."),
            Step("Fructose 1,6-bisphosphate", "Fructose 1,6-bisphosphatase", "Fructose 6-phosphate", ["+ phosphate"], oneWay: true, "The main control."),
            Step("Fructose 6-phosphate", "Phosphoglucose isomerase", "Glucose 6-phosphate"),
            Step("Glucose 6-phosphate", "Glucose 6-phosphatase", "Glucose", ["+ phosphate"], oneWay: true, "In the ER of liver and kidney. Muscle lacks it, so it keeps its glucose.")
        ]
    )

    private static let glycogenSynthesis = BoulderPathway(
        name: "Glycogen synthesis", group: "Making and storing sugar", place: "Cytosol of liver and muscle",
        idea: "Stores glucose as a large branched chain after a meal.",
        total: "Two high-energy phosphates for each glucose stored: 1 ATP and 1 UTP.",
        control: "Insulin switches glycogen synthase on. Glucagon and adrenaline switch it off.",
        link: "The liver's store keeps blood sugar steady overnight.",
        steps: [
            Step("Glucose", "Hexokinase or glucokinase", "Glucose 6-phosphate", ["− ATP"], oneWay: true),
            Step("Glucose 6-phosphate", "Phosphoglucomutase", "Glucose 1-phosphate"),
            Step("Glucose 1-phosphate", "UDP-glucose pyrophosphorylase", "UDP-glucose", ["− UTP"], "Splitting the pyrophosphate pulls it forward."),
            Step("UDP-glucose", "Glycogen synthase", "Glycogen, α-1,4 chain", ["+ UDP"], oneWay: true, "The main control. Glycogenin starts the chain."),
            Step("α-1,4 chain", "Branching enzyme", "α-1,6 branches", [], oneWay: true, "More ends mean faster storing and release.")
        ]
    )

    private static let glycogenBreakdown = BoulderPathway(
        name: "Glycogen breakdown", group: "Making and storing sugar", place: "Cytosol of liver and muscle",
        idea: "Releases stored glucose quickly between meals or during exercise.",
        total: "Mostly glucose 1-phosphate, plus a little free glucose from the branch points. No ATP spent.",
        control: "Glucagon (liver) and adrenaline switch glycogen phosphorylase on, insulin switches it off. In muscle, AMP and Ca²⁺ also speed it up.",
        link: "McArdle disease: muscle phosphorylase is missing, so hard exercise cramps.",
        steps: [
            Step("Glycogen", "Glycogen phosphorylase", "Glucose 1-phosphate", ["− phosphate"], oneWay: true, "Needs vitamin B6. Stops near a branch."),
            Step("Branch point", "Debranching enzyme", "Straight chain + free glucose", [], oneWay: true),
            Step("Glucose 1-phosphate", "Phosphoglucomutase", "Glucose 6-phosphate"),
            Step("Glucose 6-phosphate", "Glucose 6-phosphatase", "Glucose", ["+ phosphate"], oneWay: true, "Liver only. Muscle sends it into glycolysis.")
        ]
    )

    private static let betaOxidation = BoulderPathway(
        name: "Beta-oxidation", group: "Fats", place: "Mitochondrial matrix",
        idea: "Cuts fatty acids into acetyl-CoA, two carbons at a time.",
        total: "Each round: 1 FADH₂, 1 NADH, 1 acetyl-CoA. Palmitate (16 carbons) takes 7 rounds and gives about 106 ATP.",
        control: "Entry through CPT1. Malonyl-CoA, made while fat is being built, blocks it.",
        link: "During long fasts the liver turns the extra acetyl-CoA into ketone bodies for the brain.",
        steps: [
            Step("Fatty acid", "Acyl-CoA synthetase", "Acyl-CoA", ["− ATP (to AMP)"], oneWay: true, "Costs as much as 2 ATP."),
            Step("Acyl-CoA outside", "CPT1, carnitine carrier, CPT2", "Acyl-CoA in the matrix", [], oneWay: true, "The carnitine shuttle, and the main control."),
            Step("Acyl-CoA", "Acyl-CoA dehydrogenase", "trans-Δ²-Enoyl-CoA", ["+ FADH₂"], "MCAD deficiency affects this step."),
            Step("trans-Δ²-Enoyl-CoA", "Enoyl-CoA hydratase", "L-3-Hydroxyacyl-CoA", ["− H₂O"]),
            Step("L-3-Hydroxyacyl-CoA", "3-Hydroxyacyl-CoA dehydrogenase", "3-Ketoacyl-CoA", ["+ NADH"]),
            Step("3-Ketoacyl-CoA", "Thiolase", "Acetyl-CoA + shorter acyl-CoA", ["− CoA"], "Then around again, two carbons shorter.")
        ]
    )

    private static let fattyAcidSynthesis = BoulderPathway(
        name: "Fatty acid synthesis", group: "Fats", place: "Cytosol",
        idea: "Builds palmitate from acetyl-CoA when there is energy to spare.",
        total: "One palmitate: 8 acetyl-CoA, 7 ATP and 14 NADPH. Bringing the acetyl-CoA out as citrate costs more ATP.",
        control: "Acetyl-CoA carboxylase: citrate and insulin speed it up; palmitoyl-CoA, AMPK and glucagon slow it down.",
        link: "It is not beta-oxidation backwards: another place, NADPH instead of NADH, and one large enzyme.",
        steps: [
            Step("Citrate (from mitochondria)", "ATP-citrate lyase", "Acetyl-CoA + oxaloacetate", ["− ATP"], oneWay: true),
            Step("Acetyl-CoA", "Acetyl-CoA carboxylase", "Malonyl-CoA", ["− ATP", "− HCO₃⁻"], oneWay: true, "The committed step. Needs biotin."),
            Step("Acetyl + malonyl on the enzyme", "Fatty acid synthase: ketoacyl synthase", "3-Ketoacyl-ACP", ["+ CO₂"], oneWay: true),
            Step("3-Ketoacyl-ACP", "Ketoacyl reductase", "3-Hydroxyacyl-ACP", ["− NADPH"]),
            Step("3-Hydroxyacyl-ACP", "Dehydratase", "Enoyl-ACP", ["+ H₂O"]),
            Step("Enoyl-ACP", "Enoyl reductase", "Acyl-ACP, 2 carbons longer", ["− NADPH"], "Seven rounds in all, then palmitate is let go.")
        ]
    )

    private static let ureaCycle = BoulderPathway(
        name: "Urea cycle", group: "Nitrogen", place: "Liver: mitochondria, then cytosol",
        idea: "Turns toxic ammonia into urea, which leaves in the urine.",
        total: "Per urea: 3 ATP used, worth 4 high-energy phosphates. One nitrogen comes from ammonia, one from aspartate.",
        control: "Carbamoyl phosphate synthetase I works only with N-acetylglutamate.",
        link: "OTC deficiency is the most common urea cycle disorder. It is on the X chromosome and lets ammonia rise.",
        steps: [
            Step("NH₄⁺ + HCO₃⁻", "Carbamoyl phosphate synthetase I", "Carbamoyl phosphate", ["− 2 ATP"], oneWay: true, "In mitochondria. The main control."),
            Step("Carbamoyl phosphate + ornithine", "Ornithine transcarbamylase (OTC)", "Citrulline", ["+ phosphate"], "In mitochondria. Citrulline then leaves."),
            Step("Citrulline + aspartate", "Argininosuccinate synthetase", "Argininosuccinate", ["− ATP (to AMP)"], "Aspartate brings the second nitrogen."),
            Step("Argininosuccinate", "Argininosuccinate lyase", "Arginine + fumarate", [], "Fumarate links to the citric acid cycle."),
            Step("Arginine", "Arginase", "Urea + ornithine", ["− H₂O"], oneWay: true, "Ornithine goes back in for the next round.")
        ]
    )

    private static let lightReactions = BoulderPathway(
        name: "Light reactions", group: "Photosynthesis", place: "Thylakoid membrane of chloroplasts",
        idea: "Uses light to split water and to make ATP and NADPH.",
        total: "For each O₂: 8 photons, 2 NADPH and about 3 ATP.",
        control: "Light, and how fast the Calvin cycle uses the ATP and NADPH.",
        link: "The oxygen you breathe comes from the water here, not from CO₂.",
        steps: [
            Step("H₂O", "Photosystem II (P680)", "O₂ + plastoquinol", ["light", "H⁺ released"], oneWay: true),
            Step("Plastoquinol", "Cytochrome b₆f", "Reduced plastocyanin", ["H⁺ moved in"], oneWay: true),
            Step("Plastocyanin", "Photosystem I (P700)", "Reduced ferredoxin", ["light"], oneWay: true),
            Step("Ferredoxin + NADP⁺", "Ferredoxin-NADP⁺ reductase", "NADPH", ["+ NADPH"]),
            Step("ADP + phosphate", "ATP synthase", "ATP", ["+ ATP"], "Driven by the protons inside the thylakoid.")
        ]
    )

    private static let calvinCycle = BoulderPathway(
        name: "Calvin cycle", group: "Photosynthesis", place: "Stroma of chloroplasts",
        idea: "Builds sugar from CO₂ with the ATP and NADPH of the light reactions.",
        total: "Three turns fix 3 CO₂ and give 1 glyceraldehyde 3-phosphate for 9 ATP and 6 NADPH.",
        control: "Light switches several enzymes on. Rubisco works better at the higher pH and Mg²⁺ of a lit stroma.",
        link: "Rubisco also takes O₂ by mistake (photorespiration). C4 and CAM plants avoid much of that.",
        steps: [
            Step("RuBP + CO₂", "Rubisco", "3-Phosphoglycerate (2)", [], oneWay: true, "Fixes the carbon."),
            Step("3-Phosphoglycerate", "Phosphoglycerate kinase", "1,3-Bisphosphoglycerate", ["− ATP"]),
            Step("1,3-Bisphosphoglycerate", "Glyceraldehyde 3-phosphate dehydrogenase", "Glyceraldehyde 3-phosphate", ["− NADPH"], "One of every six leaves the cycle to become sugar."),
            Step("Glyceraldehyde 3-phosphate (5)", "Aldolase, transketolase and others", "Ribulose 5-phosphate (3)"),
            Step("Ribulose 5-phosphate", "Phosphoribulokinase", "RuBP", ["− ATP"], oneWay: true)
        ]
    )
}
