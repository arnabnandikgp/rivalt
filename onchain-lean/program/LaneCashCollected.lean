import LaneCashSettlement

namespace Program.LaneCashCollected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideDivide (pack)
open WideMemory (value Fits Apart Stored)
open Portfolio (Row valid settled due)
open CollectContribution (gross price weight products)
open CollectScratch (Area Fields Offsets)
open FundScratch (Tail)
open LaneCashHealth (Policy)
variable {s t u v y z : SvmState} {ctx ip risk size rate q slot r : Ptr}
  {x : Row} {p : Policy} {neg : Bool}
open LaneCashValuation (Layout weighted)
open LaneCashMove (Funds post)
open LaneCashHealth (funded)
open LaneCashDebt (charge used dust)
open LaneEndCredit (unit limit)
variable {m : Funds} {n : Ptr}
open LaneCashSettlement (Source)

structure Position (s : SvmState) (ctx : Ptr) (x : Row) : Prop where
  checkpoint : value s (ctx+160) = pack (settled x).checkpoint
  trading : value s (ctx+176) = pack (settled x).trading
  funding : value s (ctx+192) = pack (settled x).funding
  debt : value s (ctx+208) = (due x).toNat

theorem read (ok : valid x) (out : CollectNet.Output s t (ctx+160) x) : Position t ctx x := by
  have lo := (CollectContribution.bounds ok).1
  have hi := (CollectContribution.bounds ok).2.1
  have eq : pack (due x) = (due x).toNat := by unfold pack;omega
  have tr := out.trade
  have fu := out.funding
  have d := out.debt
  rw [UInt64.add_assoc,show (160:Ptr)+16 = 176 by decide] at tr
  rw [UInt64.add_assoc,show (160:Ptr)+32 = 192 by decide] at fu
  rw [UInt64.add_assoc,show (160:Ptr)+48 = 208 by decide,eq] at d
  exact ⟨out.checkpoint,tr,fu,d⟩

theorem copy (pos : Position s ctx x) (room : ctx.toNat+472 ≤ 2^64)
    (keep : ∀ j : Ptr, ctx.toNat+160 ≤ j.toNat → j.toNat < ctx.toNat+224 → t.mem j = s.mem j) :
    Position t ctx x := by
  have same (k : Nat) (lo : 160 ≤ k) (hi : k ≤ 208) :
      value t (ctx+UInt64.ofNat k) = value s (ctx+UInt64.ofNat k) := by
    have a : (ctx+UInt64.ofNat k).toNat = ctx.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun j _ _ => keep j (by omega) (by omega))
  exact ⟨(same 160 (by decide) (by decide)).trans pos.checkpoint,
    (same 176 (by decide) (by decide)).trans pos.trading,
    (same 192 (by decide) (by decide)).trans pos.funding,
    (same 208 (by decide) (by decide)).trans pos.debt⟩

theorem upper (h : Source s ctx ip risk size rate neg x p m)
    (out : CollectNet.Output s u (ctx+160) x) :
    Tail s {u with stackSp := s.stackSp} (ctx.toNat+224) := by
  have := h.below
  have room := (LaneCashValuation.area h.layout).row
  have high := h.layout.lower
  have cap := h.layout.pos
  have a : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  exact ⟨fun j _ => out.keep j (by omega) (by unfold inSpanNat;omega),rfl,out.trace⟩

theorem fraction (h : Source s ctx ip risk size rate neg x p m)
    (out : CollectNet.Output s u (ctx+160) x) : (u.readU64 (ip+149)).toNat = m.fraction := by
  have hi := h.layout.pos
  have lo := h.layout.lower
  have a : (ip+149).toNat = ip.toNat+149 := u64_add_ofNat_toNat_noWrap (k:=149) (by omega)
  have e : u.readU64 (ip+149) = s.readU64 (ip+149) :=
    (upper h out).word (by omega) (by omega)
  rw [e,h.fraction]

end Program.LaneCashCollected
