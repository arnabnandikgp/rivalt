import CrossDeficitBegin

namespace Program.CrossDeficitGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (Track changed changeable fresh next gate)
open CrossDeficitFilter (commit restrict)
open CrossDeficitStage (State Changed)
open CrossDeficitHold (hold)
open CrossDeficitVisible (write)
open CollectSequence (bind refused)
open CrossDeficitPolicy (change)
open FundChunk (Chunk)
variable {s t u v : SvmState} {ctx session p r len : Ptr} {a : Track} {ls : List Nat}

theorem rejected {raw : Raw} (im : BytesAt s p raw.data) (sz : raw.data.length = 243)
    (bad : ¬CrossDeficitChange.room raw) : change p s = .err 6010 s := by
  have hs : s.readU8 (p+213) = byte raw 213 := AccountImage.asByte im 213 (by omega)
  have hr : s.readU64 (p+214) = word raw 214 := OwnerRead.wordAt im 214 (by omega)
  have he : s.readU64 (p+222) = word raw 222 := OwnerRead.wordAt im 222 (by omega)
  have hq : s.readU64 (p+230) = word raw 230 := OwnerRead.wordAt im 230 (by omega)
  have hn : (s.readU32 (p+238)).toNat = Wire.read raw.data 238 4 := read32 im 238 (by omega)
  rw [change,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.intLoad ..),hs,hr,he,hq,SolanaM.require,
    ite_eq_right (mt (CrossDeficitChange.checked hn).mp bad)]
  rfl

structure Inputs (s : SvmState) (ctx session p r len : Ptr) (a : Track) (ls : List Nat)
    (x : Item) (xs : List Item) : Prop where
  state : State s ctx session len a ls (x::xs)
  owes : Wide.sign (ctx+112) s = .ok (decide (0 < debt x)) s
  market : s.readU32 p = x.leg.market
  writable : s.readU8 (r+ABI.accIsWritableOffset) ≠ 0 ↔ x.risk.raw.account.writable = true
  risk : BytesAt s (dataPtr r) x.risk.raw.data
  size : x.risk.raw.data.length = 243
  apart : (dataPtr session).toNat+len.toNat ≤ (dataPtr r).toNat
  order : ((x::xs).map mid).Pairwise (· < ·)

variable (h : Inputs s ctx session p r len a ls x xs)
include h

theorem later (ch : Chunk s u (dataPtr r) 243 (changed x.risk.raw)) :
    State u ctx session len a ls (x::xs) := by
  have := h.apart
  have := h.state.view.fits
  have := h.state.fit
  have := h.state.above
  have := h.state.data
  have cp : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have sl : (session+ABI.accDataLenOffset).toNat = session.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have sp : (dataPtr session+99).toNat = (dataPtr session).toNat+99 :=
    u64_add_ofNat_toNat_noWrap (k:=99) (by omega)
  have keep (q : Ptr) (high : q.toNat+8 ≤ (dataPtr r).toNat) :
      u.readU64 q = s.readU64 q :=
    MemBytes.readU64_of_mem_eq (by have := (dataPtr r).toNat_lt;omega)
      (fun j _ lt => ch.frame j (by unfold inSpanNat;omega))
  exact ⟨h.state.view,CrossDeficitStage.later h.state.table (by omega)
      (fun j _ lt => ch.frame j (by unfold inSpanNat;omega)),
    by rw [keep (ctx+144) (by omega),h.state.count],
    (keep _ (by omega)).trans h.state.size,h.state.data,h.state.fit,h.state.above⟩

theorem test (add : fresh a x) :
    if changeable x then ∃ u, Chunk s u (dataPtr r) 243 (changed x.risk.raw) ∧
      hold ctx session p r s = commit ctx session p r x.leg.market u
    else ∃ code, hold ctx session p r s = .err code s := by
  rw [CrossDeficitFilter.chosen h.state.view h.owes h.market h.state.table,ite_eq_left add,restrict]
  by_cases w : x.risk.raw.account.writable = true
  · have yes : requireWritable r 6028 s = .ok () s := (requireWritable_ok_iff ..).mpr ⟨h.writable.mpr w,rfl⟩
    rw [bind yes]
    by_cases good : CrossDeficitChange.room x.risk.raw
    · obtain ⟨both,out⟩ := CrossDeficitChange.effect (a:=x.risk.raw) h.risk h.size
      obtain ⟨u,op⟩ := both.mpr good
      rw [ite_eq_left (show changeable x from ⟨w,good⟩),bind op]
      exact ⟨u,out u op,rfl⟩
    · rw [ite_eq_right (show ¬changeable x from fun ok => good ok.2)]
      exact ⟨_,refused (rejected h.risk h.size good) _⟩
  · have no : requireWritable r 6028 s = .err 6028 s := by
      have zero := Decidable.byContradiction (fun bad => w (h.writable.mp bad))
      simp only [requireWritable,AccountView.requireWritable,AccountView.isWritable,Bind.bind,
        SolanaM.bind,rawLoadU8,zero]
      rfl
    rw [ite_eq_right (show ¬changeable x from fun ok => w ok.1)]
    exact ⟨6028,refused no _⟩

end Program.CrossDeficitGate
