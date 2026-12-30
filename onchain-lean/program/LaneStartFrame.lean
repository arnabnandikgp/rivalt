import LaneStartEconomics
import ProducerLayout

namespace Program.LaneStartFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTable (Table)
open BankSetupSpace (boundary separate)
open GovernInput (Frame)
open MakerDynamic (data name)
open FundBuffer (Source)
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n used : Nat}
    {bs cs : Bytes} {ids more : List Nat}

def size (i : Nat) := if i = 4 then 1698 else if i = 6 then 76 else if i = 7 then 157 else 191

def span (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) (q : Ptr) :=
  inSpanNat (data (accPtr p xs i)) (size i) q

structure Changes (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (ids : List Nat) : Prop where
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ q, s.stackSp.toNat ≤ q.toNat → (∀ i ∈ ids, ¬span p xs i q) → t.mem q = s.mem q
  quiet : traceOf t = traceOf s

theorem stack (fr : Frame s t used) : Changes s t p xs [] :=
  ⟨by have := fr.level;omega,fun q hi _ => fr.keep q hi,fr.trace⟩

theorem single (out : StoreImage.Updated s t (data (accPtr p xs i)) bs)
    (length : bs.length = size i) (level : t.stackSp = s.stackSp) :
    Changes s t p xs [i] :=
  ⟨by rw [level];exact Nat.le_refl _,fun q _ safe => out.frame q (by rw [length];exact safe i (by simp)),out.quiet⟩

theorem pair (out : OwnerDual.Both s t (data (accPtr p xs i)) (data (accPtr p xs j)) bs cs)
    (left : bs.length = size i) (right : cs.length = size j) (level : t.stackSp = s.stackSp) :
    Changes s t p xs [i,j] :=
  ⟨by rw [level];exact Nat.le_refl _,fun q _ safe => out.frame q
    (by rw [left];exact safe i (by simp)) (by rw [right];exact safe j (by simp)),out.quiet⟩

theorem join (a : Changes s t p xs ids) (b : Changes t u p xs more) :
    Changes s u p xs (ids ++ more) :=
  ⟨Nat.le_trans b.level a.level,fun q hi safe =>
    (b.keep q (Nat.le_trans a.level hi) (fun i x => safe i (List.mem_append_right _ x))).trans
      (a.keep q hi (fun i x => safe i (List.mem_append_left _ x))),b.quiet.trans a.quiet⟩

theorem small (i : Nat) : size i ≤ 10240 := by unfold size;split <;> first | decide | (split <;> first | decide | (split <;> decide))

variable (tab : Table s p xs len) (low : t.stackSp.toNat ≤ s.stackSp.toNat)
    (fr : Changes t u p xs ids) (bound : ∀ k ∈ ids, k < xs.length)
include tab low

theorem source (idx : i < xs.length) (im : BytesAt t (data (accPtr p xs i)) bs) :
    Source t (data (accPtr p xs i)) bs :=
  ⟨im,Nat.le_trans low (Nat.le_trans tab.below (BankTable.slot tab idx).high)⟩

include fr bound
theorem header (idx : i < xs.length) : BankFrame.same t u (accPtr p xs i) 88 := by
  intro q left right
  apply fr.keep q (Nat.le_trans low (Nat.le_trans tab.below
    (Nat.le_trans (BankTable.bound tab idx).base left)))
  intro k incl
  have inside := bound k incl
  unfold span inSpanNat
  by_cases lt : k < i
  · have sep := boundary tab lt idx (small k)
    unfold GovernRoute.data at sep
    unfold data
    omega
  · have order := BankRegion.order tab (i:=i) (j:=k) (by omega) (by omega)
    have off := (BankTable.bound tab inside).data
    unfold data
    omega

theorem retain (idx : i < xs.length) (other : i ∉ ids)
    (im : BytesAt t (data (accPtr p xs i)) bs) (fit : bs.length ≤ 10240) :
    BytesAt u (data (accPtr p xs i)) bs := by
  apply BankFundMeta.keep im
  intro q left right
  apply fr.keep q (Nat.le_trans (source tab low idx im).above left)
  intro k incl
  have inside := bound k incl
  have diff : i ≠ k := fun eq => other (eq.symm ▸ incl)
  unfold span inSpanNat
  by_cases lt : k < i
  · have sep := separate tab lt idx (small k)
    unfold GovernRoute.data at sep
    unfold data at left ⊢
    omega
  · have sep := separate tab (i:=i) (by omega) inside fit
    unfold GovernRoute.data at sep
    unfold data at right ⊢
    omega

theorem key (idx : i < xs.length) (im : BytesAt t (name (accPtr p xs i)) bs)
    (width : bs.length = 32) : BytesAt u (name (accPtr p xs i)) bs := by
  apply BankFundMeta.keep im
  rw [width]
  have held := header tab low fr bound idx
  have off := (BankTable.bound tab idx).key
  intro q left right
  unfold name at left right
  exact held q (by omega) (by omega)

end Program.LaneStartFrame
