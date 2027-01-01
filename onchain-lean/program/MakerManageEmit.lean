import MakerManageStore

namespace Program.MakerManageEmit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open MakerInitEmit (head pos start tag)
open FundBuffer (Prefix Source)
open EventBuffer (descriptor finishAt)

theorem run (len : 619 ≤ out.data.length) (fields : MakerManageFields.Image book msg out)
    (room : 664 ≤ s.stackSp.toNat)
    (key : Source s (AccountView.keyPtr a) (asBytes book.account.key))
    (data : Source s (AccountView.dataPtr a) out.data) :
    ∃ t, MakerInit.emit a s = .ok () t ∧ GovernEmit.Emits s t (configured book msg) := by
  have eventLen : (configured book msg).length = 646 := by
    rw [← MakerManageFields.payload fields]
    simp [MakerInitEvent.body,part,asBytes,width]
    omega
  obtain ⟨t,op,h⟩ := head room
  obtain ⟨u,o1,a1⟩ := h.copy key 32 (width ..)
  obtain ⟨v,o2,a2⟩ := a1.field data 42 96 (by omega)
  obtain ⟨w,o3,a3⟩ := a2.field data 10 32 (by omega)
  obtain ⟨x,o4,a4⟩ := a3.field data 182 8 (by omega)
  obtain ⟨y,o5,a5⟩ := a4.field data 142 40 (by omega)
  obtain ⟨z,o6,a6⟩ := a5.field data 190 429 (by omega)
  have final : Prefix 664 s z (pos s) (descriptor (pos s) 646 ++ configured book msg) 646 := by
    rw [← MakerManageFields.payload fields]
    simp only [MakerInitEvent.body,part,List.append_assoc] at a6 ⊢
    exact a6
  have logged := finishAt 646 (by decide) final.frame eventLen
  refine ⟨_,?_,OwnerEmit.loggedTrace _ final.frame.trace,final.frame.keeps⟩
  have cut : MakerInit.emit a = (do
      let p ← start
      let d := AccountView.dataPtr a
      memcpy (p+16+9) (AccountView.keyPtr a) 32
      memcpy (p+16+41) (d+42) 96
      memcpy (p+16+137) (d+10) 32
      memcpy (p+16+169) (d+182) 8
      memcpy (p+16+177) (d+142) 40
      memcpy (p+16+217) (d+190) 429
      sysLogData p 1) := by
    simp only [MakerInit.emit,start,GovernRole.assoc,CreateInvoke.pureBind,tag]
  rw [cut,MakerClock.bind op]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o4,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o5,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o6,?_⟩
  exact logged

end Program.MakerManageEmit
