import FeeOpenWrite
import LaneStartMarket
import BankCreateExtra

namespace Program.FeeOpenLate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (created shard marketSeeds)
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter below)
open OwnerScratch (keepInput)
open CollectSequence (bind)
open FundChunk (Chunk)
open GovernProof (Success)
variable {s t u : SvmState} {m y pid ix z count : Ptr} {b : Row} {rt : StartRule.Runtime}
    {msg : Bytes} {bump : UInt8}

structure Fresh (s : SvmState) (m y pid ix : Ptr) (rt : StartRule.Runtime)
    (msg : Bytes) (b : Row) : Prop where
  market : Address.Stored s (keyPtr m) b.raw.account.key
  data : BytesAt s (dataPtr m) b.raw.data
  high : s.stackSp.toNat ≤ (dataPtr m).toNat
  size : 83 ≤ b.raw.data.length
  room : 88 ≤ s.stackSp.toNat
  response : GovernLookup.marketResult s m pid = rt.env.derive (marketSeeds b.raw)
  zero : BytesAt s (dataPtr y) (List.replicate 59 0)
  before : (keyPtr m).toNat + 32 ≤ (dataPtr y).toNat
  after : (dataPtr y).toNat + 59 ≤ ix.toNat
  message : BytesAt s ix msg
  wide : 9 ≤ msg.length

def Stored (s t : SvmState) (y : Ptr) (b : Row) (msg : Bytes) (bump : UInt8) : Prop :=
  ∃ u, Frame s u 88 ∧ Chunk u t (dataPtr y) 59 (created b.raw msg bump)

def remaining (m y z ix count : Ptr) (bump : UInt8) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (dataPtr m) 8) == 7) 6004
  if count == 4 then
    SolanaM.require ((← loadU8 ix 8) < 4) 6011
    FeeOpen.write m y ix bump
  else
    SolanaM.require (count <= 255) 6000
    CreateWire.extra z (count-4).toUInt8.toUInt64 2 0 0

theorem parts : FeeOpen.finish m y z pid ix count bump =
    (FeeOpen.address m pid >>= fun _ => remaining m y z ix count bump) := rfl

variable (q : Fresh s m y pid ix rt msg b)
include q

theorem derived : GovernCheck.Spec s (FeeOpen.address m pid s) 88
    (rt.env.derive (marketSeeds b.raw) = some b.raw.account.key) := by
  rw [← q.response]
  exact LaneStartMarket.derived (pid:=pid) q.market q.room

theorem write (f : Frame s u 88) (bump : UInt8) :
    ∃ t, FeeOpen.write m y ix bump u = .ok () t ∧
      Chunk u t (dataPtr y) 59 (created b.raw msg bump) := by
  have hi := q.market.above
  have edge := q.before
  have later := q.after
  exact FeeOpenWrite.record (keyAfter q.market f).bytes edge (keepInput q.zero (by omega) (below f))
    (keepInput q.message (by omega) (below f)) q.wide later bump

theorem reads (f : Frame s u 88) :
    loadU8 (dataPtr m) 8 u = .ok (byte b.raw 8) u ∧ loadU8 ix 8 u = .ok (shard msg) u := by
  have hi := q.market.above
  have edge := q.before
  have later := q.after
  have wide := q.wide
  have signed := keepInput q.message (by omega) (below f)
  constructor
  · have eq : u.readU8 (dataPtr m+8) = byte b.raw 8 :=
      AccountImage.asByte (keepInput q.data q.high (below f)) 8 (by have := q.size;omega)
    rw [← eq];rfl
  · have read : u.readU8 (ix+8) = shard msg := by
      rw [shard,List.getElem?_eq_getElem (by omega)]
      exact signed.data 8 (by omega)
    rw [← read];rfl

theorem gate (f : Frame s u 88) :
    remaining m y z ix count bump u = .ok () t ↔
      count = 4 ∧ byte b.raw 8 = 7 ∧ shard msg < 4 ∧ FeeOpen.write m y ix bump u = .ok () t := by
  obtain ⟨version,signed⟩ := reads q f
  rw [remaining,bind version]
  by_cases n : count = 4
  · rw [ite_eq_left (beq_iff_eq.mpr n)]
    by_cases good : byte b.raw 8 = 7
    · rw [good,bind (show SolanaM.require ((7 : UInt8) == 7) 6004 u = .ok () u from rfl),
        bind signed]
      by_cases small : shard msg < 4
      · rw [decide_eq_true small,bind (show SolanaM.require true 6011 u = .ok () u from rfl)]
        simp only [n,small,true_and]
      · rw [decide_eq_false small]
        simp only [small,false_and,and_false,Bind.bind,SolanaM.bind,SolanaM.require,ite_false,
          Bool.false_eq_true,SolanaM.fail]
        simp
    · rw [beq_eq_false_iff_ne.mpr good]
      simp [good,Bind.bind,SolanaM.bind,SolanaM.require,SolanaM.fail]
  · simp only [beq_iff_eq,ite_false,n,bind_ok_iff,BankCreateExtra.scan,and_false,
      exists_false,false_and]

theorem finished (ok : FeeOpen.finish m y z pid ix count bump s = .ok () t) :
    count = 4 ∧ rt.env.derive (marketSeeds b.raw) = some b.raw.account.key ∧
      byte b.raw 8 = 7 ∧ shard msg < 4 ∧ Stored s t y b msg bump := by
  rw [parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,op,rest⟩ := ok
  have f := (derived q).frame _ op
  obtain ⟨four,ver,small,last⟩ := (gate q f).mp rest
  obtain ⟨post,wrote,save⟩ := write q f bump
  rw [wrote] at last
  cases last
  exact ⟨four,(derived q).iff.mp ⟨_,op⟩,ver,small,u,f,save⟩

theorem possible (z : Ptr) (bump : UInt8)
    (ok : rt.env.derive (marketSeeds b.raw) = some b.raw.account.key ∧
      byte b.raw 8 = 7 ∧ shard msg < 4) :
    Success (FeeOpen.finish m y z pid ix 4 bump s) := by
  obtain ⟨u,op⟩ := (derived q).iff.mpr ok.1
  have f := (derived q).frame _ op
  obtain ⟨post,step,_⟩ := write q f bump
  rw [parts,bind op]
  exact ⟨post,(gate q f).mpr ⟨rfl,ok.2.1,ok.2.2,step⟩⟩

end Program.FeeOpenLate
