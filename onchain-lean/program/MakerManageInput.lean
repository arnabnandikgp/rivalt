import MakerManageAccess

namespace Program.MakerManageInput
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open MakerManageBank
variable (h : Context s p xs len e keys)
open MakerManageAccess (entered)
open MakerClock (stamp)

abbrev arg (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  BankWire.message s p xs len

def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) :=
  xs.length = 3 ∧ BankAlias.Distinct keys xs.length ∧ Select s p len xs ∧
  Prepared s p xs len e ∧ valid e (row s p xs 2) (arg s p xs len) = true

include h

theorem decision :
    Accept s p xs len e keys ↔ xs.length = 3 ∧ BankOriginal.Unique xs ∧
      Select s p len xs ∧ Prepared s p xs len e ∧
      valid e (row s p xs 2) (arg s p xs len) = true := by
  rw [Accept,BankAlias.distinct h.serial]

theorem ready (ok : gate p len xs s = .ok () t) :
    MakerManageClock.Ready t (OwnerPair.message p xs) e (arg s p xs len) := by
  obtain ⟨_,_,auth,fr⟩ := entered h ok
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have level := fr.level
  have room := h.room
  have align := h.align
  have low := h.input.low
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  exact ⟨OwnerScratch.keepInput im hi (below fr),by omega,by omega,by omega,by omega,
    congrArg UInt64.toNat (tr.2.1.trans h.slot),by rw [arg,message,BankWire.length];exact auth.2⟩

theorem check (ok : gate p len xs s = .ok () t) :
    update p xs t =
      match MakerManageCheck.fault e (row s p xs 2) (arg s p xs len) with
      | none => MakerManage.write (accPtr p xs 2) (OwnerPair.message p xs)
        (word (row s p xs 2) 182) (stamp t)
      | some (code,used) => .err code (if used then stamp t else t) := by
  obtain ⟨three,orig,auth,fr⟩ := entered h ok
  have image := MakerHeader.later (image h (i := 2) (by omega) orig) fr
  exact MakerManageCheck.complete (ready h ok) image.bytes (size auth.1)

theorem clock (ok : gate p len xs s = .ok () t) : Frame s (stamp t) 272 :=
  compose (entered h ok).2.2.2 (MakerManageClock.read (ready h ok)).2.1

theorem input (ok : gate p len xs s = .ok () t) :
    MakerManageWrite.Input (stamp t) (accPtr p xs 2) (OwnerPair.message p xs) (row s p xs 2)
      (arg s p xs len) := by
  obtain ⟨three,orig,auth,_⟩ := entered h ok
  have fr := clock h ok
  have tab := table h orig
  have im := MakerHeader.later (image h (i := 2) (by omega) orig) fr
  have bb := BankTable.bound (i := 2) tab (by omega)
  have size := MakerManageRule.size auth.1
  obtain ⟨hi,bytes,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have limit := (BankSlot.setup h.input.wire h.input.low
    (BankTable.member (i := 2) (by omega)) (orig 2 (by omega))).2
  have top := fr.level
  have room := h.room
  have low := h.input.low
  have base := bb.base
  have pos := bb.key
  refine ⟨im.info.address.bytes,im.bytes,OwnerScratch.keepInput bytes hi (below fr),
    (ready h ok).width,size,by omega,?_,(BankSpan.before bb).1,?_⟩
  · unfold name;omega
  · rw [row,BankTable.size] at size
    exact Nat.le_trans (Nat.add_le_add_left size _) limit

end Program.MakerManageInput
