import FundIndex

namespace Program.FundRoll
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def deadline (stop : Ptr) (f : Raw) := stop + FundContext.period f

def roll (fp stop old e : Ptr) (k : Ptr → SolanaM Unit) : SolanaM Unit := do
  let endWord := stop+(← Fund.seconds fp)
  SolanaM.require (endWord < 0x8000000000000000 && old != 0xffffffffffffffff) 6010
  storeU64 e 224 endWord
  k endWord

variable {s : SvmState} {fp stop old e : Ptr} {a f : Raw}

theorem valueAt (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63) (f : Raw) :
    ((deadline stop f).toNat : Int) = FundFinalPlan.next a f := by
  have := (FundContext.profile f).2
  rw [deadline,UInt64.toNat_add,(FundContext.profile f).1,Nat.mod_eq_of_lt (by omega)]
  unfold FundFinalPlan.next;omega

theorem guard (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63)
    (eq : old.toNat = epoch a) (f : Raw) :
    (deadline stop f < 0x8000000000000000 && old != 0xffffffffffffffff) = true ↔
    FundFinalPlan.next a f < 2^63 ∧ epoch a+1 < 2^64 := by
  have := valueAt lo hi f
  have := old.toNat_lt
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,bne_iff_ne,
    Ne,← UInt64.toNat_inj,show (0x8000000000000000:Ptr).toNat = 2^63 by rfl,
    show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl]
  omega

theorem signed (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63)
    (bound : FundFinalPlan.next a f < 2^63) :
    (deadline stop f).toBitVec.toInt = FundFinalPlan.next a f := by
  have eq := valueAt lo hi f
  rw [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  omega

theorem encodeTime (v : Ptr) (x : Int) (eq : v.toBitVec.toInt = x) :
    encode 8 v.toNat = enc 8 x := by
  rw [← eq,← (GovernRenew.bits v).1];rfl

theorem run {k : Ptr → SolanaM Unit} {Q : Prop} {F : SvmState → Prop}
    (im : BytesAt s fp f.data) (len : f.data.length = 283)
    (lo : (stop.toNat : Int) = int a 205 8) (hi : stop.toNat < 2^63)
    (eq : old.toNat = epoch a) (room : e.toNat+240 ≤ fp.toNat)
    (tail : ∀ t (v : Ptr), v.toBitVec.toInt = FundFinalPlan.next a f → epoch a+1 < 2^64 →
      Chunk s t (e+224) 8 (enc 8 (FundFinalPlan.next a f)) → Spec t (k v) Q F) :
    Spec s (roll fp stop old e k) ((FundFinalPlan.next a f < 2^63 ∧ epoch a+1 < 2^64) ∧ Q) F := by
  have top := fp.toNat_lt
  have pos : (e+224).toNat = e.toNat+224 := u64_add_ofNat_toNat_noWrap (k := 224) (by omega)
  unfold roll
  apply loadThen (FundContext.seconds im len)
  apply requireThen (guard lo hi eq f)
  rintro ⟨bound,inc⟩
  have sign := signed lo hi bound
  have out := FundChunk.word s (e+224) (deadline stop f) (by omega)
  rw [encodeTime _ _ sign] at out
  exact skip (show storeU64 e 224 (deadline stop f) s = .ok () _ from rfl)
    (tail _ _ sign inc out)

end Program.FundRoll
