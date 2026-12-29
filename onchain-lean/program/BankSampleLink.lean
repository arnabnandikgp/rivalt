import BankSampleRuntime

namespace Program.BankSampleLink
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm
open BankSampleRuntime GovernRoute

theorem order (tab : Table s p xs len) (n : xs.length = 8)
    (b : Body xs (receiver s p xs len)) :
    (AccountView.keyPtr (slots p xs len).r).toNat+32 ≤ (AccountView.dataPtr (slots p xs len).x).toNat ∧
    (AccountView.dataPtr (slots p xs len).m).toNat+83 ≤ (AccountView.dataPtr (slots p xs len).a).toNat := by
  have idx : 0 < xs.length := by omega
  have key := (BankTable.bound tab idx).key
  have high := BankRegion.offset tab (i := 7) (by omega)
  have low := BankRegion.offset tab (i := 5) (by omega)
  have le := BankRegion.order tab (i := 0) (j := 7) (by decide) (by omega)
  have next := BankRegion.ends tab (i := 2) (j := 5) (by omega) (by decide) (by omega)
  rw [b.market.width] at next
  change (AccountView.keyPtr (accPtr p xs 0)).toNat+32 ≤ (data p xs 7).toNat ∧
    (data p xs 2).toNat+83 ≤ (data p xs 5).toNat
  omega

theorem linked (h : Sampler s p xs 168 e keys) (n : xs.length = 8)
    (sel : Selected 168 (message s p xs 168)) (b : Body xs (receiver s p xs 168))
    (cfg : FundConfig.Valid (row s p xs 6)) :
    FundSampleInput.Linked s p xs (slots p xs) e (inputRows s p xs) (message s p xs 168) := by
  have tab := table h n b
  have bytes := BankLayout.instruction tab.wire tab.below
  have calls := h.service n sel b
  obtain ⟨left,mid⟩ := order tab n b
  have risk := BankFundRuntime.data h.toBase (by omega) b.risk
  have fund := BankFundRuntime.data h.toBase (by omega) b.funding
  have acc := BankFundRuntime.data h.toBase (by omega) b.accumulator
  exact ⟨tab.wire,n,rfl,sel.2,BankWire.length ..,bytes.2.1,bytes.1,cfg,
    images h n b,clock h,calls.address,calls.role,left,mid,BankTable.next tab risk fund.index,
    BankTable.next tab fund acc.index,BankTable.tail tab acc⟩

end Program.BankSampleLink
