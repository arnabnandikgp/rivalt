import BankSampleBody

namespace Program.BankSampleRuntime
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents BankWire BankTable BankAuthority FundSampleAdmission FundSampleRoute
open GovernInput GovernLookup BankObserved BankOriginal OwnerScratch GovernCheck
variable {s t u v : SvmState} {p q len pid mp fp xp : Ptr} {xs ys : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {post : Raw} {log : Bytes}
open BankSampleForm

structure Services (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Env) : Prop where
  address : Responses s (slots p xs) e (inputRows s p xs)
  role : ∀ t, FundSampleAdmission.admit (slots p xs) s = .ok () t →
    FundSampleClock.Answer t (slots p xs) e (inputRows s p xs)

structure Sampler (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop extends BankFundRuntime.Base s p xs len e keys where
  room : 1176 ≤ s.stackSp.toNat
  positive : 0 ≤ e.clock.time
  service : xs.length = 8 → Selected len (message s p xs len) → Body xs (receiver s p xs len) →
    Services s p xs e

def Configured (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  xs.length = 8 → Selected len (message s p xs len) → Body xs (receiver s p xs len) →
    FundConfig.Valid (row s p xs 6)

theorem clock (h : Sampler s p xs len e keys) : FundSampleClock.Runtime s e :=
  ⟨h.room,h.serialized.low,h.aligned,h.slot,h.now,h.positive⟩

theorem table (h : Sampler s p xs 168 e keys) (n : xs.length = 8)
    (b : Body xs (receiver s p xs 168)) : Table s p xs 168 :=
  ⟨h.serialized.wire,h.serialized.low,BankSampleForm.distinct n b⟩

theorem imagesAt (h : BankFundRuntime.Base s p xs len e keys) (n : xs.length = 8)
    (b : Body xs (receiver s p xs len)) : Images s (slots p xs len) e (inputRows s p xs) := by
  have tab : Table s p xs len := ⟨h.serialized.wire,h.serialized.low,BankSampleForm.distinct n b⟩
  have pid := (BankLayout.instruction tab.wire tab.below).2.2
  rw [h.id] at pid
  have idx : 0 < xs.length := by omega
  have signer := BankTable.slot tab idx
  obtain ⟨_,base,_,_,fit⟩ := BankLayout.slot tab.wire (BankTable.member idx) b.reporter
  have high := Nat.le_trans tab.below base
  have pos : (accPtr p xs 0+ABI.accIsSignerOffset).toNat = (accPtr p xs 0).toNat+1 :=
    u64_add_ofNat_toNat_noWrap (k := 1) (by omega)
  exact ⟨pid,signer.info.marker,signer.signer,high,by change _ ≤ (accPtr p xs 0+_).toNat;omega,
    signer.info.address,
    BankTable.image tab (BankFundRuntime.data h (by omega) b.domain),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.market),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.state),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.role),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.risk),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.funding),
    BankTable.image tab (BankFundRuntime.data h (by omega) b.accumulator),
    BankTable.size.trans b.domain.width,BankTable.size.trans b.market.width,BankTable.size.trans b.state.width,
    BankTable.size.trans b.role.width,BankTable.size.trans b.risk.width,BankTable.size.trans b.funding.width,
    BankTable.size.trans b.accumulator.width⟩

theorem images (h : Sampler s p xs 168 e keys) (n : xs.length = 8)
    (b : Body xs (receiver s p xs 168)) : Images s (slots p xs) e (inputRows s p xs) :=
  imagesAt h.toBase n b

end Program.BankSampleRuntime
