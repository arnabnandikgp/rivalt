import BankAttachShape

namespace Program.BankAttachEffect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open AttachmentRisk Venue.Membership
variable {r : Runtime} {o m a out : Raw}

def allowed (r : Runtime) (o m a : Raw) :=
  OwnerContract.CanAttach r o m a (OwnerAdmission.target a) ∧ BankPolicy.room m

theorem specification :
    (∃ after, OwnerContract.Attached r o m a ([o,after,a],[])) ↔ allowed r o m a := by
  rw [allowed,BankPolicy.revision]
  constructor
  · rintro ⟨_,terms,seq,rev,_⟩
    exact ⟨terms,seq,rev⟩
  rintro ⟨terms,seq,rev⟩
  exact ⟨_,terms,seq,rev,rfl⟩

structure Effect (m a out : Raw) : Prop where
  header : out.account = m.account ∧ out.data.length = 1698 ∧ out.data.take 101 = m.data.take 101
  revision : (word out 101).toNat = (word m 101).toNat + 1
  mandate : (out.data.drop 109).take 41 = (m.data.drop 109).take 41
  ordered : (slots out).Pairwise before
  unique : ((slots out).map Prod.fst).Nodup
  members : (slots out).Perm (fresh (OwnerAdmission.target a) :: slots m)
  length : read out.data 150 4 = read m.data 150 4 + 1 ∧ read out.data 150 4 ≤ 16
  free : word out (154 + 96 * read out.data 150 4) = 0
  cash : word out 83 = word m 83
  exposure : OwnerBook.exposure out = OwnerBook.exposure m
  risk : ∀ book : Book,
    BankSendEffect.funds book out = BankSendEffect.funds book m ∧
    ∀ mid, total book out mid lots = total book m mid lots ∧
      total book out mid marked = total book m mid marked ∧
      total book out mid contribution = total book m mid contribution

theorem effect (sorted : (slots m).Pairwise before)
    (spec : OwnerContract.Attached r o m a ([o,out,a],[])) : Effect m a out := by
  have size := spec.1.1.2.2.2.1
  have update := ((OwnerAdmission.specification ..).mp spec).2
  have ⟨ha,sz,head,delegate,rev,_⟩ := updateFrame size sorted update
  have ⟨members,ordered,unique,limit,session⟩ := SlotWire.readback size sorted update
  have ⟨exposure,cash⟩ := OwnerBook.attachPreserved size sorted update
  have count := members.length_eq
  simp only [slots,List.length_cons,List.length_map,List.length_range] at count
  exact ⟨⟨ha,sz,head⟩,rev,delegate,ordered,unique,members,⟨count,limit⟩,session,cash,
    exposure,fun book => AttachmentRisk.unchanged book sorted spec⟩

theorem book (sorted : (slots m).Pairwise before)
    (rule : OwnerContract.Attached r o m a ([o,out,a],[])) :
    OwnerBook.Preserved [o,m,a] [o,out,a] := by
  have host := (OwnerContract.attach_iff r ⟨0,0⟩ _ _ _ _).mpr rule
  exact OwnerBook.conserved (by intros o' m' a' eq; cases eq; exact sorted) host

open BankWire BankTriple BankAttachOrder
variable {b d f : SerializedAccSpec}

theorem decision (h : BankAttach.Request s p b d f len r) :
    GovernProof.Success (OwnerWire.entry p s) ↔
      allowed r (owner s p b d f) (margin s p b d f) (target s p b d f) := by
  rw [BankWireMany.forwarded h.input.wire h.sizeIx (.inr (.inl h.tag)) rfl,
    BankAttach.accepted h]
  exact specification

theorem arguments {data : Bytes} (op : data.take 8 = tag) :
    OwnerEnvelope.arguments [o,m,a] data = tag := by
  simp [OwnerEnvelope.arguments,OwnerEnvelope.transfer,OwnerEnvelope.attach,op,tag,OwnerErrors.ix]

theorem committed (h : BankAttach.Request s p b d f len r)
    (ok : OwnerWire.entry p s = .ok () t) :
    BankTripleReceipt.Decoded tag s t p b d f len r [] ∧
    target t p b d f = target s p b d f ∧ traceOf t = traceOf s ∧
    (∀ i, i < 3 → s.readU64 (accPtr p [b,d,f] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [b,d,f] i+ABI.accLamportsOffset)) ∧
    Effect (margin s p b d f) (target s p b d f) (margin t p b d f) := by
  rw [BankWireMany.forwarded h.input.wire h.sizeIx (.inr (.inl h.tag)) rfl] at ok
  have ⟨stable,fixed,quiet,rule,_⟩ := BankAttachReceipt.committed h ok
  change BankTriple.target t p b d f = BankTriple.target s p b d f at fixed
  unfold BankAttach.market at rule
  rw [stable.owner,fixed] at rule
  have host := (OwnerContract.attach_iff r (BankOutcome.clock s) _ _ _ _).mpr rule
  refine ⟨⟨stable,?_,?_,?_⟩,fixed,quiet,BankWireTriple.rent h.input stable,effect h.sorted rule⟩
  · rw [stable.owner,fixed]
    exact host
  · rw [OwnerTriple.noneLogged]
    exact quiet
  · rw [stable.owner,fixed]
    exact book h.sorted rule

end Program.BankAttachEffect
