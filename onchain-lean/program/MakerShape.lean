import MakerComplete

namespace Program.MakerShape
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
/-! A local-pricing book stores the complete 429-byte shape at offset 190.
Creation and management validate that shape. Publication may only use and
preserve it. The local maker's slot limit is 800. -/

structure Region where
  stop : Nat
  offset : Nat
  slope : Nat

def region (xs : Bytes) (base i : Nat) : Region :=
  let p := base + 24*i
  ⟨Wire.read xs p 8,Wire.read xs (p+8) 8,Wire.read xs (p+16) 8⟩

def start (xs : Bytes) (base i : Nat) : Nat :=
  if i = 0 then 0 else (region xs base (i-1)).stop

def last (xs : Bytes) (base i : Nat) : Nat :=
  let r := region xs base i
  r.offset + r.slope * (r.stop - start xs base i - 1)

def Active (xs : Bytes) (base i : Nat) :=
  let r := region xs base i
  start xs base i < r.stop ∧ r.stop ≤ 100000000 ∧
    (i = 0 ∨ last xs base (i-1) ≤ r.offset) ∧ r.offset ≤ 1000000 ∧
    r.slope ≤ 1000 ∧ last xs base i ≤ 1000000

def Ladder (xs : Bytes) (base count : Nat) :=
  count ≤ 8 ∧ ∀ i, i < 8 →
    if i < count then Active xs base i else region xs base i = ⟨0,0,0⟩

def Valid (xs : Bytes) (k : Nat) :=
  k+429 ≤ xs.length ∧
  (Wire.read xs k 1 = 0 ∨ Wire.read xs k 1 = 1 ∨ Wire.read xs k 1 = 3) ∧
  (1 ≤ Wire.read xs (k+1) 2 ∧ Wire.read xs (k+1) 2 ≤ 800) ∧
  (RiskWire.signed xs (k+3) 8).natAbs ≤ 100000000 ∧
  (1 ≤ Wire.read xs (k+11) 8 ∧ Wire.read xs (k+11) 8 ≤ 100000000) ∧
  Wire.read xs (k+19) 8 ≤ 1000 ∧ Wire.read xs (k+27) 8 ≤ 100000000 ∧
  Wire.read xs (k+35) 8 ≤ 100000000 ∧
  (0 < Wire.read xs (k+43) 1 ∨ 0 < Wire.read xs (k+44) 1) ∧
  Ladder xs (k+45) (Wire.read xs (k+43) 1) ∧ Ladder xs (k+237) (Wire.read xs (k+44) 1)

def depth (xs : Bytes) (base count : Nat) :=
  if count = 0 then 0 else (region xs base (count-1)).stop

theorem bounded {xs : Bytes} {base count : Nat} (h : Ladder xs base count) :
    depth xs base count ≤ 100000000 ∧ (0 < count → 0 < depth xs base count) := by
  unfold depth
  split
  · omega
  · have cap := h.1
    have lastRegion := h.2 (count-1) (by omega)
    rw [ite_eq_left (show count-1 < count by omega)] at lastRegion
    exact ⟨lastRegion.2.1,fun _ => Nat.lt_of_le_of_lt (Nat.zero_le _) lastRegion.1⟩

def Limits (b : Raw) :=
  (1 ≤ Wire.read b.data 191 2 ∧ Wire.read b.data 191 2 ≤ 800) ∧
  depth b.data 235 (Wire.read b.data 233 1) ≤ 100000000 ∧
  depth b.data 427 (Wire.read b.data 234 1) ≤ 100000000 ∧
  (0 < depth b.data 235 (Wire.read b.data 233 1) ∨ 0 < depth b.data 427 (Wire.read b.data 234 1))

theorem limits {b : Raw} (h : Valid b.data 190) : Limits b := by
  obtain ⟨_,_,ttl,_,_,_,_,_,side,bid,ask⟩ := h
  exact ⟨ttl,(bounded bid).1,(bounded ask).1,side.imp (bounded bid).2 (bounded ask).2⟩

end Program.MakerShape
