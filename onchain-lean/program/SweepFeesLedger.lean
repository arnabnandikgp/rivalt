import SweepFeesPair

namespace Program.SweepFeesLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open SweepFeesMath (plus minus before able)
open LaneEndSigns (wordNat)
open SweepFeesClassify (Balances widths)
open SweepFeesPair (pair sizeOfPair readPair other transferred transferredLen staged stagedLen
  splitLen stagedSeq transferSeq)

theorem debitLive (wide : 76 ≤ b.l.raw.data.length) :
    (debit b).length = b.l.raw.data.length :=
  (overwrite (transferred b) _ 68 (by rw [width,transferredLen wide];omega)).1.trans (transferredLen wide)
theorem laneLive (wide : 69 ≤ b.f.raw.data.length) :
    (classified b).length = b.f.raw.data.length :=
  (overwrite (staged b) _ 61 (by rw [width,stagedLen wide];omega)).1.trans (stagedLen wide)

theorem ledger (wide : 76 ≤ b.l.raw.data.length) (ok : accounting b) (fit : bounds b) :
    let z := result b
    active z = active b-atoms b ∧ posted z = posted b+atoms b-payout b ∧
    settled z = settled b ∧ lseq z = lseq b+1 := by
  have small := ok.2.1
  have bound := (SweepFeesMath.fit ok).2.2.1
  unfold allocated cap at small
  have first := readPair (base:=b.l.raw.data) (i:=44) (x:=active b-atoms b)
    (y:=posted b+atoms b-payout b) (by omega) (by omega) (by omega)
  let endBytes := put (transferred b) 68 (encode 8 (lseq b+1))
  have old (j : Nat) (sm : j+8 ≤ 68) :
      Wire.read endBytes j 8 = Wire.read (transferred b) j 8 :=
    disjointPut _ _ _ _ _ (by rw [width,transferredLen wide];omega) (.inl sm)
  exact ⟨(old 44 (by decide)).trans first.1,(old 52 (by decide)).trans first.2,
    (old 60 (by decide)).trans (other (by omega) _ _ _ (.inr (by decide))),
    read_put (transferred b) _ _ _ (by rw [transferredLen wide];omega) fit.2.2.1⟩

theorem fees (wide : 69 ≤ b.f.raw.data.length) (ok : accounting b) (fit : bounds b) :
    let z := result b
    protocol z = protocol b+retained b ∧ accrued z = 0 ∧ carry z = fraction b ∧ fseq z = fseq b+1 := by
  have first := readPair (base:=b.f.raw.data) (i:=44) (y:=0)
    (by omega) ok.2.2.2.1 (by decide)
  let endBytes := put (staged b) 61 (encode 8 (fseq b+1))
  have old (j k : Nat) (sm : j+k ≤ 61) : Wire.read endBytes j k = Wire.read (staged b) j k :=
    disjointPut _ _ _ _ _ (by rw [width,stagedLen wide];omega) (.inl sm)
  have before (j : Nat) (sm : j+8 ≤ 60) :
      Wire.read endBytes j 8 = Wire.read (SweepFeesPair.split b) j 8 :=
    (old _ _ (by omega)).trans (disjointPut _ _ _ _ _ (by rw [splitLen wide];simp;omega) (.inl sm))
  refine ⟨(before 44 (by decide)).trans first.1,(before 52 (by decide)).trans first.2,?_,
    read_put (staged b) _ _ _ (by rw [stagedLen wide];omega) fit.2.2.2⟩
  have r : fraction b < 256 := by have := (SweepFeesMath.carrySplit ok).2.2.1;omega
  change (UInt8.ofNat (Wire.read endBytes 60 1)).toNat = _
  rw [old 60 1 (by decide),show Wire.read (staged b) 60 1 = fraction b from
    read_put (SweepFeesPair.split b) 60 1 (fraction b) (by rw [splitLen wide];omega) r,
    UInt8.toNat_ofNat',Nat.mod_eq_of_lt r]

theorem cleared {r : Row} (wide : r.raw.data.length = 59) :
    count (zero r) = 0 ∧ Wire.read (zero r).raw.data 51 8 = 0 :=
  readPair (base:=r.raw.data) (i:=43) (x:=0) (y:=0) (by omega) (by decide) (by decide)

theorem pending (keys : SweepFeesRule.set rt b) : atoms (result b) = 0 := by
  obtain ⟨a,c,d,e⟩ := keys
  change count (zero b.c0) + count (zero b.c1) + count (zero b.c2) + count (zero b.c3) = 0
  rw [(cleared a.2.2.2.1).1,(cleared c.2.2.2.1).1,(cleared d.2.2.2.1).1,(cleared e.2.2.2.1).1]

end Program.SweepFeesLedger
