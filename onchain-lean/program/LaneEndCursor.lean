import LaneEndStages
import BankWithdrawalCursor

namespace Program.LaneEndCursor
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts LaneEndResidual GovernInput
open BankTable (descriptor record)
variable {p len q n seen fault : Ptr} {xs : List SerializedAccSpec} {i used num : Nat}
    (h : BankObserved.Input s p xs len) (frame : Frame s t used)

theorem decrease (eq : n.toNat = num+1) : n ≠ 0 ∧ (n-1).toNat = num := by
  have nonzero : n ≠ 0 := by intro z;rw [z,UInt64.toNat_zero] at eq;omega
  have one : (1:Ptr).toNat = 1 := rfl
  rw [UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,one];omega),one]
  exact ⟨nonzero,by omega⟩

include h frame

theorem step (next : i+1 < xs.length) (fresh : (descriptor xs (i+1)).isDup = false)
    (nz : n ≠ 0) :
    validate (accPtr p xs i) n seen t = validate (accPtr p xs (i+1)) (n-1) seen t := by
  have marker := BankWithdrawalCursor.read h frame next
  rw [BankWithdrawalCursor.marker,fresh] at marker
  have mark : rawLoadU8 (accPtr p xs (i+1)) t = .ok ABI.nonDupMarker t := by
    change SvmStep.ok (t.readU8 _) t = _
    rw [marker]
    rfl
  rw [validate,dite_eq_right nz,MakerClock.bind (BankWithdrawalCursor.next h frame (by omega)),MakerClock.bind mark]
  rfl

theorem valid (fresh : BankOriginal.Unique xs) (enough : i+1+num ≤ xs.length)
    (eq : n.toNat = num) : validate (accPtr p xs i) n seen t = .ok () t := by
  induction num generalizing i n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp eq
    rw [z,validate]
    rfl
  | succ num ih =>
    obtain ⟨nz,left⟩ := decrease eq
    have next : i+1 < xs.length := by omega
    rw [step h frame next (fresh _ next) nz]
    exact ih (by omega) left

variable {id : Key}
    (fresh : BankOriginal.Unique xs) (keyAt : AccountImage.KeyAt t q id)
include keyAt

theorem searchStep (next : i+1 < xs.length) (original : (descriptor xs (i+1)).isDup = false)
    (nz : n ≠ 0) :
    seek (accPtr p xs i) q n fault t =
      if (record s p xs (i+1)).account.key == id then .ok (accPtr p xs (i+1)) t
      else seek (accPtr p xs (i+1)) q (n-1) fault t := by
  have hdr := (BankSlot.setup h.wire h.low (BankTable.member next) original).1.info
  have stored := OwnerScratch.keepInput hdr.address.bytes hdr.address.above
    (show OwnerScratch.Below s t t.stackSp from ⟨rfl,frame.keep⟩)
  have mark : rawLoadU8 (accPtr p xs (i+1)) t = .ok ABI.nonDupMarker t :=
    congrArg (fun a => SvmStep.ok a t) ((frame.keep _ hdr.above).trans hdr.marker)
  have same : pubkeyEq (AccountView.keyPtr (accPtr p xs (i+1))) q t =
      .ok ((record s p xs (i+1)).account.key == id) t := by
    refine (pubkeyEq_ok_iff ..).mpr ⟨?_,rfl⟩
    rw [Bool.eq_iff_iff,beq_iff_eq,decide_eq_true_eq,AccountImage.keyEq stored.data keyAt]
    rfl
  rw [seek,dite_eq_right nz,MakerClock.bind (BankWithdrawalCursor.next h frame (by omega)),
    MakerClock.bind mark,beq_self_eq_true,ite_eq_left rfl,MakerClock.bind same]
  split <;> rfl

def Match (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat)
    (t : SvmState) (fault : Ptr) : Option Raw → SvmStep Ptr → Prop
  | none, step => step = .err fault t
  | some a, step => ∃ j, i < j ∧ j < xs.length ∧ record s p xs j = a ∧ step = .ok (accPtr p xs j) t

omit h frame keyAt in
theorem nextMatch (xs : List SerializedAccSpec) (s t : SvmState) (p fault : Ptr) (id : Key) (i : Nat)
    (rest : List Raw) (res : SvmStep Ptr) (next : i+1 < xs.length)
    (tail : Match s p xs (i+1) t fault (RiskWire.lookup rest id) res) :
    Match s p xs i t fault (RiskWire.lookup (record s p xs (i+1)::rest) id)
      (if (record s p xs (i+1)).account.key == id then .ok (accPtr p xs (i+1)) t else res) := by
  unfold RiskWire.lookup at *
  rw [List.find?_cons]
  cases cmp : (record s p xs (i+1)).account.key == id with
  | true => exact ⟨i+1,by omega,next,rfl,rfl⟩
  | false =>
    cases found : rest.find? (fun x => x.account.key == id) with
    | none => rw [found] at tail;exact tail
    | some a =>
      rw [found] at tail
      obtain ⟨j,lo,hi,bound,run⟩ := tail
      exact ⟨j,by omega,hi,bound,run⟩

attribute [local irreducible] Match RiskWire.lookup

include fresh in
theorem search (enough : i+1+num = xs.length) (eq : n.toNat = num) (fault : Ptr) :
    Match s p xs i t fault (RiskWire.lookup ((BankTable.records s p xs).drop (i+1)) id)
      (seek (accPtr p xs i) q n fault t) := by
  induction num generalizing i n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp eq
    rw [List.drop_eq_nil_of_le (by rw [BankTable.count];omega),z,seek,dite_eq_left rfl,RiskWire.lookup]
    rw [show List.find? (fun x : Raw => x.account.key == id) [] = none by rfl,Match]
    rfl
  | succ num ih =>
    obtain ⟨nz,left⟩ := decrease eq
    have next : i+1 < xs.length := by omega
    have hi : i+1 < (BankTable.records s p xs).length := by rw [BankTable.count];exact next
    have row : (BankTable.records s p xs)[i+1] = record s p xs (i+1) := by
      have atIndex := BankTable.readAt (s:=s) (p:=p) next
      rw [List.getElem?_eq_getElem hi] at atIndex
      exact Option.some.inj atIndex
    rw [searchStep h frame keyAt next (fresh _ next) nz,List.drop_eq_getElem_cons hi,row]
    have tail := ih (i:=i+1) (n:=n-1) (by omega) left
    have hit := @Program.LaneEndCursor.nextMatch xs s t p fault id i ((BankTable.records s p xs).drop (i+1+1))
      (seek (accPtr p xs (i+1)) q (n-1) fault t) next tail
    exact hit

end Program.LaneEndCursor
