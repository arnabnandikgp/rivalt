import JournalOpenParents

namespace Program.JournalOpenWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open JournalOpenSpace (Between Layout)
open JournalOpenParents (Parents)
open FundChunk (Chunk)
variable {count : Ptr}

/-- The full output includes both the shard and every untouched byte
of the System allocation. The grant is a limit, never a funding entry. -/
theorem written (im : Parents s q f) (place : Layout q f)
    (zero : BytesAt s (dataPtr q.y) (List.replicate 204 0))
    (signed : BytesAt s q.ix msg) (wide : 16 ≤ msg.length) (bump : UInt8) :
    ∃ t, JournalOpen.write q.d q.m q.i q.y q.ix bump s = .ok () t ∧
      Chunk s t (dataPtr q.y) 204 (created f msg bump) := by
  have last := place.last
  have bound := q.ix.toNat_lt
  have before (a : Ptr) (r : Row) (h : Between q.g a q.y r) :
      (keyPtr a).toNat+32 ≤ (dataPtr q.y).toNat := by
    have := place.owner
    have := place.target
    obtain ⟨_,mid,right⟩ := h
    omega
  have h := StartWrite.beginRecord s (dataPtr q.y) 0x94bbb0cb5d3e1bf2 bump (by omega)
  obtain ⟨t,dom,c⟩ := MakerInitSpan.append h im.dom.key.bytes 32 (width ..) (by decide)
    (by omega) (.inr (before _ _ place.dom))
  obtain ⟨u,mkt,d⟩ := MakerInitSpan.append c im.market.key.bytes 32 (width ..) (by decide)
    (by omega) (.inr (before _ _ place.market))
  obtain ⟨v,ins,e⟩ := MakerInitSpan.append d im.insurance.key.bytes 32 (width ..) (by decide)
    (by omega) (.inr (before _ _ place.insurance))
  have loc : (dataPtr q.y+106).toNat = (dataPtr q.y).toNat+106 :=
    u64_add_ofNat_toNat_noWrap (k:=106) (by omega)
  have shard := e.join (FundChunk.half v (dataPtr q.y+106) 0 (by omega)) rfl (by omega)
  obtain ⟨w,save,full⟩ := MakerInitSpan.field shard signed 8 8 wide (by omega)
  refine ⟨w,?_,StartWrite.vacant (i:=116) (n:=88) zero full (by decide)⟩
  simp only [JournalOpen.write,Create.init,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    storeU8,rawStoreU8,storeU16,rawStoreU16,UInt64.add_zero]
  change memcpy (dataPtr q.y+10) (keyPtr q.d) 32 _ = _ at dom
  change memcpy (dataPtr q.y+42) (keyPtr q.m) 32 _ = _ at mkt
  change memcpy (dataPtr q.y+74) (keyPtr q.i) 32 _ = _ at ins
  simp only [dom,mkt,ins]
  exact save

def finish (q : Slots) (len count : Ptr) (bump : UInt8) :=
  JournalOpen.finish q.d q.m q.i q.y q.z q.ix len count bump

theorem gate (signed : BytesAt s q.ix msg) (size : msg.length = len.toNat) :
    finish q len count bump s = .ok () t ↔ count = 7 ∧ allowed msg ∧
      JournalOpen.write q.d q.m q.i q.y q.ix bump s = .ok () t := by
  by_cases n : count = 7
  · have width : len ≥ 16 ↔ 16 ≤ msg.length := by
      rw [ge_iff_le,UInt64.le_iff_toNat_le,size];rfl
    simp only [finish,JournalOpen.finish,beq_iff_eq,ite_eq_left n,and_iff_right n]
    simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,loadU64_ok_iff,width,allowed]
    constructor
    · rintro ⟨_,⟨large,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨bound,rfl⟩,save⟩
      rw [UInt64.le_iff_toNat_le,show (8:Ptr) = UInt64.ofNat 8 by rfl,read64 signed 8 large] at bound
      exact ⟨⟨large,bound⟩,save⟩
    · rintro ⟨⟨large,bound⟩,save⟩
      refine ⟨_,⟨large,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,save⟩
      rw [UInt64.le_iff_toNat_le,show (8:Ptr) = UInt64.ofNat 8 by rfl,read64 signed 8 large]
      exact bound
  · simp only [finish,JournalOpen.finish,beq_iff_eq,ite_eq_right n]
    simp only [n,bind_ok_iff,
      BankCreateExtra.scan,and_false,exists_false,false_and]

end Program.JournalOpenWrite
