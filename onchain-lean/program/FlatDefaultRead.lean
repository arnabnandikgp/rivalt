import FlatDefaultAdjust

namespace Program.FlatDefaultRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultData (Width)
open FlatDefaultBudget (charges residues)
open LaneEndSigns (wordNat)
variable {a d : Bytes} {i k j m x y : Nat}

structure Block (a d : Bytes) (i k x : Nat) : Prop where
  length : d.length = a.length
  here : Wire.read d i k = x
  keep : ∀ j m, j+m ≤ i ∨ i+k ≤ j → Wire.read d j m = Wire.read a j m

theorem block (a : Bytes) (i k x : Nat) (room : i+k ≤ a.length) (fit : x < 256^k) :
    Block a (put a i (encode k x)) i k x := by
  have len := width k x
  have space : i+(encode k x).length ≤ a.length := by rw [len];exact room
  exact ⟨(overwrite a _ i space).1,read_put _ _ _ _ room fit,fun j m sep =>
    disjointPut _ _ _ _ _ space (by rw [len];exact sep)⟩

theorem Block.before (h : Block a d i k x) (j m : Nat) (ge : j+m ≤ i := by decide) :
    Wire.read d j m = Wire.read a j m := h.keep j m (.inl ge)

theorem Block.after (h : Block a d i k x) (j m : Nat) (ge : i+k ≤ j := by decide) :
    Wire.read d j m = Wire.read a j m := h.keep j m (.inr ge)

theorem Block.next (h : Block a d i k x) (j m y : Nat) (room : j+m ≤ a.length)
    (fit : y < 256^m) : Block d (put d j (encode m y)) j m y :=
  block _ _ _ _ (by rw [h.length];exact room) fit

theorem decode (eq : Wire.read a i k = x) (room : i+k ≤ a.length) :
    (a.drop i).take k = encode k x := by
  have len : ((a.drop i).take k).length = k := by simp;omega
  have h := (Output.recover ((a.drop i).take k)).2
  rw [len] at h
  rw [←eq]
  exact h.symm

theorem residual (acc : accounting b) : pending b < 2^128 :=
  Nat.lt_trans (residues acc).2.2.1 (by decide : scale < 2^128)

theorem expense (acc : accounting b) : gross b < 2^64 :=
  Nat.lt_of_le_of_lt (charges acc.2.2.2.1).2.1 (by decide : cap < 2^64)

structure Journal (b z : Bundle) : Prop where
  epoch : period z = FlatDefaultRule.epoch b
  charge : old z = gross b
  pending : prior z = FlatDefaultRule.pending b
  paid : Wire.read z.j.raw.data 148 16 = Wire.read b.j.raw.data 148 16 + draw b
  returned : Wire.read z.j.raw.data 164 16 = Wire.read b.j.raw.data 164 16 + refund b
  applied : Wire.read z.j.raw.data 180 16 = Wire.read b.j.raw.data 180 16 + face b
  sequence : Wire.read z.j.raw.data 196 8 = Wire.read b.j.raw.data 196 8 + 1

theorem journal (w : Width b) (acc : accounting b) (ok : room b) : Journal b (result b) := by
  have wide := w.j
  have e := block b.j.raw.data 116 8 (epoch b) (by omega) (OwnerDelegate.readBound _ _ _)
  have a := e.next 124 8 (gross b) (by omega) (expense acc)
  have c := a.next 132 16 (pending b) (by rw [e.length];omega) (residual acc)
  have d := c.next 148 16 _ (by rw [a.length,e.length];omega) ok.2.2.1
  have f := d.next 164 16 _ (by rw [c.length,a.length,e.length];omega) ok.2.2.2.1
  have g := f.next 180 16 _ (by rw [d.length,c.length,a.length,e.length];omega) ok.2.2.2.2
  have h := g.next 196 8 _ (by rw [f.length,d.length,c.length,a.length,e.length];omega) ok.2.1
  exact ⟨(h.before 116 8).trans ((g.before 116 8).trans ((f.before 116 8).trans
      ((d.before 116 8).trans ((c.before 116 8).trans ((a.before 116 8).trans e.here))))),
    (h.before 124 8).trans ((g.before 124 8).trans ((f.before 124 8).trans
      ((d.before 124 8).trans ((c.before 124 8).trans a.here)))),
    (h.before 132 16).trans ((g.before 132 16).trans ((f.before 132 16).trans
      ((d.before 132 16).trans c.here))),
    (h.before 148 16).trans ((g.before 148 16).trans ((f.before 148 16).trans d.here)),
    (h.before 164 16).trans ((g.before 164 16).trans f.here),
    (h.before 180 16).trans g.here,h.here⟩

end Program.FlatDefaultRead
