import LaneCashChange
import CollectCopy

namespace Program.LaneCashPacked
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

structure Packed (s : SvmState) (ctx : Ptr) (x : Row) (a : Accounts) : Prop where
  position : LaneCashCollected.Position s ctx x
  price : value s (ctx+432) = x.price.toNat
  index : value s (ctx+448) = pack x.index
  dust : value s (ctx+224) = LaneCashDebt.dust (due x).toNat (money a).fraction

theorem released (h : LaneCashReleased.Output s t ctx x (money a)) :
    Packed t ctx x a := ⟨h.position,h.px,h.idx,h.surplus⟩

theorem keep (h : Packed s ctx x a) (room : ctx.toNat+472 ≤ 2^64)
    (frame : ∀ j : Ptr, ctx.toNat+160 ≤ j.toNat → j.toNat < ctx.toNat+464 → t.mem j = s.mem j) :
    Packed t ctx x a := by
  have eq (i : Nat) (lo : 160 ≤ i) (hi : i ≤ 448) :
      value t (ctx+UInt64.ofNat i) = value s (ctx+UInt64.ofNat i) := by
    have off : (ctx+UInt64.ofNat i).toNat = ctx.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega) (fun j _ _ => frame j (by omega) (by omega))
  exact ⟨LaneCashCollected.copy h.position room (fun j _ _ => frame j (by omega) (by omega)),
    (eq 432 (by decide) (by decide)).trans h.price,(eq 448 (by decide) (by decide)).trans h.index,
    (eq 224 (by decide) (by decide)).trans h.dust⟩

theorem words (s : SvmState) (q : Ptr) (fit : q.toNat+32 ≤ 2^64) :
    BytesAt s q (encode 16 (value s q) ++ encode 16 (value s (q+16))) := by
  have off : (q+16).toNat = q.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  exact ⟨by simp only [List.length_append,width];omega,Output.join (n:=16) (width ..)
    (WideMemory.bytes s q (by unfold WideMemory.Fits;omega)).data
    (WideMemory.bytes s (q+16) (by unfold WideMemory.Fits;omega)).data⟩

theorem body (h : Packed s ctx x a) (ok : valid x) (fit : ctx.toNat+472 ≤ 2^64) :
    BytesAt s (ctx+160) (CollectCopy.body x) := by
  have off : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have d := CollectContribution.bounds ok
  have raw : pack (due x) = (due x).toNat := by unfold pack;omega
  apply CollectCopy.bytes _ (by omega)
  refine ⟨h.position.checkpoint,?_,?_,?_⟩
  · rw [UInt64.add_assoc,show (160:Ptr)+16 = 176 by decide,h.position.trading]
  · rw [UInt64.add_assoc,show (160:Ptr)+32 = 192 by decide,h.position.funding]
  · rw [UInt64.add_assoc,show (160:Ptr)+48 = 208 by decide,h.position.debt,raw]

theorem px (ok : valid x) : x.price.toNat = pack x.price := by
  have price := (CollectContribution.pieces ok).2.1
  have hi : Portfolio.priceLimit < 2^128 := by decide
  have lo : 0 ≤ Portfolio.quantum := by decide
  rw [pack,Int.emod_eq_of_lt (Int.le_trans lo price.1) (Int.lt_of_le_of_lt price.2.1 hi)]

theorem inputs (h : Packed s ctx x a) (ok : valid x) (fit : ctx.toNat+472 ≤ 2^64)
    (below : s.stackSp.toNat ≤ ctx.toNat) (im : Source s p pos.data)
    (size : pos.data.length = 157) :
    LaneCashClaimBody.Inputs s ctx p pos (out a x y pair ks) := by
  have one : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have two : (ctx+208).toNat = ctx.toNat+208 := u64_add_ofNat_toNat_noWrap (k:=208) (by omega)
  have three : (ctx+432).toNat = ctx.toNat+432 := u64_add_ofNat_toNat_noWrap (k:=432) (by omega)
  have rate := words s (ctx+432) (by omega)
  have amount := words s (ctx+208) (by omega)
  have eq := px ok
  rw [UInt64.add_assoc,show (432:Ptr)+16 = 448 by decide,h.price,eq,h.index] at rate
  rw [UInt64.add_assoc,show (208:Ptr)+16 = 224 by decide,h.position.debt,h.dust] at amount
  exact ⟨im,size,⟨rate,by omega⟩,⟨body h ok fit,by omega⟩,⟨amount,by omega⟩⟩

end Program.LaneCashPacked
