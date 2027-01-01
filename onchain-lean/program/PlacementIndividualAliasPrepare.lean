import PlacementIndividualAliasFinish

namespace Program.PlacementIndividualAliasPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasBase (Base high)
open PlacementMarketMove (Room)
open PlacementCrossPrepare (finish)
open PlacementCrossWalk (walk)
open CollectRows (Book)
variable {b : Book} {target margin record listing gen : Ptr} {mid : UInt32}

open PlacementIndividualAliasFinish (Result afterWalk)

theorem split (mid : UInt32) (target n : Ptr) (ctx ma : Ptr) :
    (do
      PlacementTotals.start (ctx+160)
      PlacementMarkets.group ctx ma target n 0
      PlacementMarkets.group ctx ma target n 4
      PlacementMarkets.group ctx ma target n 8
      PlacementMarkets.group ctx ma target n 12
      let i ← if target == 16 then PlacementInsert.insert ma mid else pure target
      storeU64 ctx 80 i
      loadU64 (PlacementInsert.ptr ma i) 76 : SolanaM Ptr) =
      (walk ctx ma target n >>= fun _ => finish ctx ma target mid) := by
  simp only [walk,finish,GovernRole.assoc]

theorem prepared (h : Base s t p xs len b m) (room : Room b.p)
    (space : 3840 ≤ t.stackSp.toNat)
    (ok : PlacementMarkets.prepare b.ctx b.p margin record listing t = .ok gen u) :
    Result t u b xs := by
  rw [PlacementMarkets.prepare,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,pair,step⟩ := ok
  have same := ((requireKeyEq_ok_iff ..).mp pair).2
  subst v
  rw [bind (RouteRule.byteLoad ..),bind (RouteRule.byteLoad ..),bind_ok_iff,OwnerContext.one] at step
  obtain ⟨v,gate,step⟩ := step
  have same := ((require_ok_iff ..).mp gate).2
  subst v
  rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one] at step
  obtain ⟨v,limit,step⟩ := step
  rw [require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le] at limit
  obtain ⟨bound,same⟩ := limit
  subst v
  change _ ≤ 16 at bound
  rw [bind (RouteRule.intLoad ..),bind_ok_iff] at step
  obtain ⟨target,v,found,step⟩ := step
  have same := ((PlaceIndex.search h.margin h.size bound).mp found).2
  subst v
  rw [split,bind_ok_iff,OwnerContext.one] at step
  obtain ⟨w,run,post⟩ := step
  have exit := PlacementIndividualAliasWalk.checked h (by omega) bound run
  have result := afterWalk exit room post
  have top : s.stackSp.toNat ≤ 0x400000000 := h.win.view.bank.low
  exact ⟨result.bits,fun j ge away =>
    (result.keep j ge away).trans (h.win.view.frame.keep j (by omega)).symm⟩

end Program.PlacementIndividualAliasPrepare
