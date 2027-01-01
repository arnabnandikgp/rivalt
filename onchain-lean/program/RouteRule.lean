import RouteCheck
import PlaceTerms
import StartGrant

namespace Program.RouteRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
variable {s t : SvmState} {f g : SolanaM Unit} {P Q : Prop}

structure Judges (s : SvmState) (op : SolanaM Unit) (P : Prop) : Prop where
  pass : P → op s = .ok () s
  deny : ¬P → op s = .err 6025 s

theorem result (h : Judges s f P) : f s = .ok () t ↔ P ∧ t = s := by
  by_cases yes : P
  · simp [h.pass yes,yes,eq_comm]
  · simp [h.deny yes,yes]

theorem chain (a : Judges s f P) (b : Judges s g Q) :
    Judges s (f >>= fun _ => g) (P ∧ Q) := by
  constructor
  · rintro ⟨x,y⟩
    rw [bind (a.pass x),b.pass y]
  · intro no
    by_cases x : P
    · rw [bind (a.pass x),b.deny (fun y => no ⟨x,y⟩)]
    · simp only [Bind.bind,SolanaM.bind,a.deny x]

theorem requireOnly {c : Bool} (h : c = true ↔ P) :
    Judges s (SolanaM.require c 6025) P := by
  constructor
  · intro ok;simp [SolanaM.require,h.mpr ok,SolanaM.pure]
  · intro no;simp [SolanaM.require,h,no,SolanaM.fail]

def Domain (ix : Bytes) (signing market : Raw) :=
  BitVec.ofNat 256 (Wire.read ix 0 32) = key signing 42 ∧
  PlaceShape.bit ix 32 = 7 ∧ Wire.read ix 33 2 = 7 ∧
  Wire.read signing.data 74 2 = 7 ∧ Wire.read ix 35 4 = Wire.read market.data 42 4

def Authority (actor : Key) (ma : Raw) (now : Int) :=
  actor = key ma 42 ∨
  actor = key ma 109 ∧ (byte ma 149 &&& (if byte ma 79 = 1 then 8 else 1)) ≠ 0 ∧
    now < (word ma 141).toBitVec.toInt

def Current (ix : Bytes) (ma record : Raw) (gen : Ptr) :=
  Wire.read ix 64 8 = Wire.read ma.data 101 8 ∧
  Wire.read ix 72 8 = Wire.read record.data 108 8 ∧
  Wire.read ix 80 8 = gen.toNat ∧ 0 < gen.toNat ∧
  Wire.read ix 88 8 = Wire.read record.data 116 8

def Recent (seen slot : Nat) (published now : Int) :=
  seen ≤ slot ∧ slot - seen ≤ 4000 ∧ 0 ≤ published ∧ published ≤ now ∧ now - published ≤ 600

def Window (ix : Bytes) (risk : Raw) (slot : Nat) (now : Int) :=
  slot < Wire.read ix 96 8 ∧ now < (PlaceTerms.word ix 104).toBitVec.toInt ∧
  now < (word risk 205).toBitVec.toInt ∧
  Recent (Wire.read risk.data 119 8) slot (word risk 127).toBitVec.toInt now

def Valid (ix : Bytes) (signing market ma record risk : Raw) (actor : Key)
    (gen : Ptr) (slot : Nat) (now : Int) :=
  Domain ix signing market ∧ Authority actor ma now ∧ Current ix ma record gen ∧
  Window ix risk slot now

theorem byteLoad (s : SvmState) (p i : Ptr) : loadU8 p i s = .ok (s.readU8 (p+i)) s := rfl
theorem halfLoad (s : SvmState) (p i : Ptr) : loadU16 p i s = .ok (s.readU16 (p+i)) s := rfl
theorem intLoad (s : SvmState) (p i : Ptr) : loadU32 p i s = .ok (s.readU32 (p+i)) s := rfl
theorem wordLoad (s : SvmState) (p i : Ptr) : loadU64 p i s = .ok (s.readU64 (p+i)) s := rfl

end Program.RouteRule
