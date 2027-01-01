import AdlPermitBody

namespace Program.AdlPermitPublish
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitSpace (Layout)
open AdlPermitHeader (Images)
open AdlPermitAllocation (Staged)
open AdlPermitBody (Verified)
open GovernInput (Frame below keyAfter)
variable {z : SvmState}

structure Input (t : SvmState) (q : Slots) (b : Bundle) (msg : Bytes) : Prop where
  data : Data t q b
  layout : Layout q b
  key : Address.Stored t (keyPtr q.dst) b.dst.raw.account.key
  low : t.stackSp.toNat ≤ (dataPtr q.dst).toNat
  fresh : BytesAt t (dataPtr q.dst) (Creation.zeros 208)
  ix : BytesAt t q.ix msg
  high : t.stackSp.toNat ≤ q.ix.toNat

theorem prepared (im : Images s q rt b) (lay : Layout q b) (stage : Staged s t q rt b)
    (ix : BytesAt s q.ix msg) (high : s.stackSp.toNat ≤ q.ix.toNat) :
    Input t q b msg := by
  have key := im.dst.info.address
  have top := lay.last
  refine ⟨AdlPermitSpace.prepared im lay stage,lay,⟨Nat.le_trans stage.2.stack key.above,
    BankSetupMap.read stage.2 key.bytes key.above lay.left ?_⟩,
    Nat.le_trans stage.2.stack (Nat.le_trans im.low im.dst.high),stage.1.zero,
    FundEvent.move ix (fun j _ _ => AdlPermitSpace.kept lay stage.2 _ (by omega) (by omega)),
    Nat.le_trans stage.2.stack high⟩
  rw [width];exact lay.key

theorem write (h : Input t q b msg) (read : Verified t u d b) :
    AdlPermitWrite.Sources u q b msg := by
  obtain ⟨n,fr⟩ := read.frame
  have im := h.data.later fr
  have lay := h.layout
  have o := lay.owner
  have p := lay.target
  have last := lay.last
  obtain ⟨_,ek,ev⟩ := lay.e
  obtain ⟨_,rk,ro⟩ := lay.role
  exact ⟨⟨im.e.bytes,OwnerScratch.keepInput h.ix h.high (below fr),by omega,by omega⟩,
    im.e.key.bytes,im.role.key.bytes,by omega,by omega,
    OwnerScratch.keepInput h.fresh h.low (below fr)⟩

theorem sources (h : Input t q b msg) (read : Verified t u d b)
    (c : Chunk u v (dataPtr q.dst) 208 (permit msg b k)) :
    AdlPermitEvent.Sources v q d b msg := by
  obtain ⟨n,fr⟩ := read.frame
  have im := h.data.later fr
  have dst := keyAfter h.key fr
  have lay := h.layout
  have o := lay.owner
  have p := lay.target
  have key := lay.key
  have start := lay.left
  have g := lay.payer
  have coin := lay.coin
  have last := lay.last
  have level : v.stackSp.toNat ≤ t.stackSp.toNat := by rw [c.level];have := fr.level;omega
  have low := h.low
  have endAt := read.low
  obtain ⟨_,ek,ev⟩ := lay.e
  refine ⟨⟨c.keep im.e.bytes (.inr (by omega)),by rw [c.level];exact im.e.above⟩,
    ⟨c.keep im.e.key.bytes (.inr ?_),by rw [c.level];exact im.e.key.above⟩,
    ⟨c.keep dst.bytes (.inr ?_),by rw [c.level];exact dst.above⟩,
    ⟨c.keep im.g.bytes (.inr ?_),by rw [c.level];exact im.g.above⟩,
    ⟨c.keep (OwnerScratch.keepInput h.ix h.high (below fr)) (.inl (by omega)),Nat.le_trans level h.high⟩,
    ⟨c.keep read.amount (.inr ?_),by rw [c.level];exact read.high⟩⟩
  all_goals simp only [address,asBytes,AdlPermitEligibility.value,width];omega

structure Effect (t z : SvmState) (q : Slots) (b : Bundle) (msg : Bytes) (k : UInt8) : Prop where
  payload : BytesAt z (dataPtr q.dst) (permit msg b k)
  keep : ∀ j : Ptr, t.stackSp.toNat ≤ j.toNat → ¬inSpanNat (dataPtr q.dst) 208 j → z.mem j = t.mem j
  trace : traceOf z = traceOf (OwnerTriple.logged t [event msg b])

theorem posted (h : Input t q b msg) (read : Verified t u d b) (ok : admitCase rt slot msg b rest k) :
    ∃ z, AdlPermitWire.publish q d k (named msg) u = .ok () z ∧ Effect t z q b msg k := by
  obtain ⟨v,first,c⟩ := AdlPermitWrite.written (AdlPermitBytes.facts ok) (write h read) k
  obtain ⟨z,second,emit⟩ := AdlPermitEvent.posted ok (sources h read c) (by rw [c.level];exact read.room)
  obtain ⟨n,fr⟩ := read.frame
  have le : v.stackSp.toNat ≤ t.stackSp.toNat := by rw [c.level];have := fr.level;omega
  exact ⟨z,(bind_ok_iff ..).mpr ⟨(),v,first,second⟩,
    ⟨FundEvent.move c.write.data (fun j lo _ => emit.keep j (Nat.le_trans le (Nat.le_trans h.low lo))),
      fun j lo out => (emit.keep j (Nat.le_trans le lo)).trans ((c.frame j out).trans (fr.keep j lo)),
      emit.trace.trans (OwnerEmit.loggedTrace _ (c.write.quiet.trans fr.trace))⟩⟩

end Program.AdlPermitPublish
