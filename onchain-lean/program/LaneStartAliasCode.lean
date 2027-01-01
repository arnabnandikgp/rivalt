import LaneStartAliasAuth

namespace Program.LaneStartAliasCode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartScope (Scope Away later together)
open MakerDynamic (data name)
open LaneStartWire (Find)
variable (wire : BankObserved.Input s p xs len) (many : 14 ≤ xs.length)
open LaneStartOriginal (Early marker address)
variable (fixed : Early xs) (fr : Scope s u p xs)

include wire many fixed fr
theorem beyond (hi : 9 ≤ i) (lt : i < xs.length) (q : Ptr)
    (lo : (accPtr p xs i).toNat ≤ q.toNat) : u.mem q = s.mem q := by
  have who := BankFundSpace.slot wire (i := 1) (by omega) (fixed _ (by decide))
  have m := BankFundSpace.slot wire (i := 7) (by omega) (fixed _ (by decide))
  have r := BankFundSpace.slot wire (i := 8) (by omega) (fixed _ (by decide))
  have a := BankRegWindow.order wire (i := 1+1) (j := i) (by omega) (by omega)
  have b := BankRegWindow.order wire (i := 7+1) (j := i) (by omega) (by omega)
  have c := BankRegWindow.order wire (i := 8+1) (j := i) hi (by omega)
  have low := wire.low
  have base := who.low
  have fund := who.funds
  have left := m.owner
  have right := r.owner
  have one := who.pad
  have two := m.pad
  have three := r.pad
  apply fr.keep _ (by omega)
  unfold Away Outside inSpanNat payer position lane
  rw [show (157:Ptr).toNat = 157 by rfl,show (191:Ptr).toNat = 191 by rfl]
  exact ⟨⟨by omega,by omega⟩,⟨by omega,by omega⟩⟩


theorem view (lo : 9 ≤ i) (idx : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    ProducerRule.View u (accPtr p xs i) (row s p xs i) := by
  have a := (BankSlot.setup wire.wire wire.low (BankTable.member idx) orig).1
  have slot := BankFundSpace.slot wire idx orig
  have data := slot.data
  have fit := slot.pad
  have edge := (accPtr p xs (i+1)).toNat_lt
  have frame := beyond wire many fixed fr lo idx
  have off : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have fix : BankFundMeta.Fixed s u (accPtr p xs i) :=
    ⟨by omega,fr.stack,fun q l _ => frame q l,fun q l _ => frame q (by omega)⟩
  refine ⟨⟨BankFundMeta.info fix a.info,Nat.le_trans fr.stack (Nat.le_trans wire.low a.high),
    BankFundMeta.keep a.data ?_,by rw [row,BankTable.size];exact UInt64.toNat_lt _⟩,
    (BankFundMeta.bit fix 3 (by decide)) ▸ a.executable⟩
  intro q l _
  unfold MakerDynamic.data at l
  exact frame q (by omega)

theorem digest : Address.Stored u (data (reg p xs)+174)
    (BankWire.identity (readPubkey u (data (reg p xs)+174))) := by
  have slot := BankFundSpace.slot wire (i:=3) (by omega) (fixed _ (by decide))
  have hi := Nat.le_trans fr.stack (Nat.le_trans wire.low slot.low)
  have fit := slot.pad
  have pos := slot.data
  have edge := (accPtr p xs (3+1)).toNat_lt
  have off : (AccountView.dataPtr (accPtr p xs 3)+174).toNat = (accPtr p xs 3).toNat+262 := by
    have add : (AccountView.dataPtr (accPtr p xs 3)+174).toNat =
        (AccountView.dataPtr (accPtr p xs 3)).toNat+174 :=
      u64_add_ofNat_toNat_noWrap (k:=174) (by omega)
    omega
  unfold data reg
  exact BankWire.stored (by omega) (by omega)

theorem lateStep (room : 1160 < u.stackSp.toNat) (aligned : u.stackSp.toNat % 8 = 0)
    (ok : late p len xs u = .ok () v) :
    xs.length = 14 ∧ (descriptor xs 9).isDup = false ∧
    (descriptor xs 10).isDup = false ∧ Frame u v 512 := by
  rw [LaneStartLate.parts] at ok
  obtain ⟨⟨⟩,q,hit,step⟩ := (bind_ok_iff ..).mp ok
  obtain ⟨pm,cm,frame⟩ := LaneStartAliasAuth.auth wire many fixed fr room hit
  obtain ⟨⟨⟩,z,test,code⟩ := (bind_ok_iff ..).mp step
  simp only [LaneStartApproval.shape,bind_ok_iff,OwnerContext.one,require_ok_iff] at test
  obtain ⟨m,⟨_,eq⟩,count,same⟩ := test
  subst m z
  rw [beq_iff_eq,← UInt64.toNat_inj,MakerRoute.countEq wire.wire] at count
  have after := later fr frame
  have depth := frame.level
  have space : ProducerSlice.Space q := by
    refine ⟨by omega,?_⟩
    unfold ProducerSlice.base
    rw [u64_sub_toNat_noWrap (by change 48 ≤ q.stackSp.toNat;omega),
      show (48 : Ptr).toNat = 48 by rfl]
    omega
  have im : ProducerVerified.Input q (producer p xs) (LaneStartRoute.code p xs)
      (data (reg p xs)+174) (row s p xs 9) (row s p xs 10)
      (BankWire.identity (readPubkey q (data (reg p xs)+174))) :=
    ⟨view wire many fixed after (by decide) (by omega) pm,
     view wire many fixed after (by decide) (by omega) cm,digest wire many fixed after,space⟩
  exact ⟨count,pm,cm,compose frame (ProducerVerified.successFrame im code)⟩

end Program.LaneStartAliasCode
