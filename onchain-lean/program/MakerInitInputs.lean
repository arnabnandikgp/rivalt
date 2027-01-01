import MakerInitPlace

namespace Program.MakerInitInputs
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

include h four sel left right

theorem ready (size : 577 ≤ len.toNat) :
    MakerInitClock.Ready u (ixPtr p xs) (runtime s e) (message s p xs len) := by
  obtain ⟨call,_⟩ := h.bookCall four sel _ _ left
  obtain ⟨next,room,align,slot⟩ := h.priceCall four sel _ _ _ _ left right
  have below := Nat.le_trans next.stack call.stack
  obtain ⟨low,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  refine ⟨⟨im.fits,?_⟩,Nat.le_trans below low,room,align,Nat.le_trans below h.input.low,
    congrArg UInt64.toNat slot,by rw [message,BankWire.length];exact size⟩
  intro j hi
  have loc := MakerInitPlace.layout (MakerInitBank.table h) four
  have fit := im.fits
  have off : (ixPtr p xs+UInt64.ofNat j).toNat = (ixPtr p xs).toNat+j :=
    u64_add_ofNat_toNat_noWrap (by unfold ixPtr;omega)
  have keep : Outside p xs (ixPtr p xs+UInt64.ofNat j) := by
    rcases loc with ⟨_,_,_,l,_,ob,_,db,r,oa,_,da,_,endAt⟩
    unfold Outside inSpanNat
    exact ⟨by omega,by omega,by omega⟩
  rw [MakerInitPlace.keep call next _ (by rw [off];exact Nat.le_trans low (Nat.le_add_right _ _)) keep]
  exact im.data j hi

theorem inputs (size : 577 ≤ len.toNat) :
    MakerInitWrite.Input u (actor p xs) (dstB p xs) (dstP p xs) (ixPtr p xs) (row s p xs 0)
      (row s p xs 1) (message s p xs len) ∧ u.stackSp.toNat ≤ (name (actor p xs)).toNat := by
  have bank := MakerInitBank.mapping h four sel
  obtain ⟨_,_,price,_⟩ := MakerInitFunds.paid bank left right
  have clock := ready h four sel left right size
  have call := (h.bookCall four sel _ _ left).1
  have next := (h.priceCall four sel _ _ _ _ left right).1
  have below := Nat.le_trans next.stack call.stack
  have key := bank.first.dest.address
  have loc := MakerInitPlace.layout (MakerInitBank.table h) four
  rcases loc with ⟨lo,high,keyLo,l,k,ob,_,db,r,oa,_,da,_,endAt⟩
  have saved : BytesAt u (name (dstB p xs)) (Governance.asBytes (row s p xs 1).account.key) := by
    have src : BytesAt s (name (dstB p xs)) (Governance.asBytes (row s p xs 1).account.key) := key.bytes
    refine ⟨src.fits,?_⟩
    intro j hi
    rw [Governance.asBytes,width] at hi
    have fit := src.fits
    rw [Governance.asBytes,width] at fit
    have off : (name (dstB p xs)+UInt64.ofNat j).toNat = (name (dstB p xs)).toNat+j :=
      u64_add_ofNat_toNat_noWrap (by omega)
    have keep : Outside p xs (name (dstB p xs)+UInt64.ofNat j) := by
      unfold Outside inSpanNat
      exact ⟨by omega,by omega,by omega⟩
    rw [MakerInitPlace.keep call next _ (by omega) keep]
    exact src.data j _
  have room := clock.room
  exact ⟨⟨price.signer.bytes,saved,price.zero,clock.image,clock.width,by omega,by omega,keyLo,
    by omega,by omega,endAt⟩,by omega⟩

end Program.MakerInitInputs
