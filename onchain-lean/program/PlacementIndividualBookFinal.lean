import PlacementIndividualBookSequence

namespace Program.PlacementIndividualBookFinal
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBookSequence (Ready Posted run receipt)
open PlacementIndividualBookFunds (opening previous balance)
open PlacementIndividualBookFrame (Outside)
open PlacementIndividualOutputHeader (row)
open PlacementPostingPrice (fee)
open IndividualRead (terms)

variable {s t : SvmState} {m r p ix k x prior total : Ptr} {i : Nat}
    {ma rec old : Raw} {raw msg : Bytes} {rt : StartRule.Runtime} {actor : Key} {done : Bool}

def event (ma rec old : Raw) (msg : Bytes) (actor : Key) (prior total : Ptr) :=
  let dst := row old msg ma.account.key (key rec 10) actor (total-prior-fee msg)
  RestingPayload.payload dst.data (terms dst) total

/-- The writer's final state contains both the new live order and every
financial change proved at the preceding booking step. -/
structure Final (s t : SvmState) (m r p : Ptr) (i : Nat) (ma rec old : Raw) (raw msg : Bytes)
    (rt : StartRule.Runtime) (actor : Key) (prior total : Ptr) (done : Bool) : Prop where
  posted : Posted s t m r p i ma rec old raw msg rt actor prior total done
  complete : done = true
  covered : previous old ≤ Wire.read raw 84 8
  reserved : (t.readU64 (slot m i+84)).toNat =
    Wire.read raw 84 8 - previous old + (total-prior-fee msg).toNat + (fee msg).toNat
  count : (t.readU32 (slot m i+92)).toNat = Wire.read raw 92 4 + RestingSlot.bit (opening old)
  aggregate : t.readU64 (m+91) = total
  retained : total.toNat - (t.readU64 (slot m i+84)).toNat =
    (word ma 91).toNat - Wire.read raw 84 8
  margin : (t.readU64 (m+101)).toNat = Wire.read ma.data 101 8 + 1
  execution : (t.readU64 (r+108)).toNat = Wire.read rec.data 108 8 + 1
  nonce : (t.readU64 (r+116)).toNat = Wire.read rec.data 116 8 + 1
  amount : (Individual.fields p >>= PackedRead.amount) t = .ok (total-prior) t
  trace : traceOf t = traceOf (OwnerTriple.logged s [event ma rec old msg actor prior total])
  keep : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat → Outside m r (slot m i) z →
    ¬inSpanNat p 390 z → t.mem z = s.mem z

variable (h : Ready s m r p ix k x i ma rec old raw msg rt actor prior total)
include h

theorem readback (out : Posted s t m r p i ma rec old raw msg rt actor prior total done) :
    Final s t m r p i ma rec old raw msg rt actor prior total done := by
  obtain ⟨v,book,written⟩ := out
  obtain ⟨covered,amount,_,retained⟩ := balance h.priorOk h.charge book
  have after := h.after
  have above := h.booking.above
  have apart := h.booking.apart
  have limit := p.toNat_lt
  have small := h.booking.small
  have pos := h.booking.room.pos i (Nat.le_of_lt small)
  have keep (j : Ptr) (lo : m.toNat ≤ j.toNat) (hi : j.toNat < p.toNat) : t.mem j = v.mem j :=
    written.receipt.kept j (by rw [book.level];omega) (by unfold inSpanNat;omega)
  have wordAt (q : Ptr) (lo : m.toNat ≤ q.toNat) (hi : q.toNat+8 ≤ p.toNat) :
      t.readU64 q = v.readU64 q :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))
  have count : t.readU32 (slot m i+92) = v.readU32 (slot m i+92) := by
    have atCount : (slot m i+92).toNat = (slot m i).toNat+92 :=
      u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
    exact MemBytes.readU32_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))
  have a : (slot m i+84).toNat = (slot m i).toNat+84 :=
    u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (m+91).toNat = m.toNat+91 := u64_add_ofNat_toNat_noWrap (k:=91) (by omega)
  have c : (m+101).toNat = m.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have d : (r+108).toNat = r.toNat+108 := u64_add_ofNat_toNat_noWrap (k:=108) (by omega)
  have e : (r+116).toNat = r.toNat+116 := u64_add_ofNat_toNat_noWrap (k:=116) (by omega)
  refine ⟨⟨v,book,written⟩,book.allowed.2.2.1,covered,?_,?_,?_,?_,?_,?_,?_,written.amount,
    written.receipt.trace.trans (OwnerEmit.loggedTrace _ book.trace),?_⟩
  · rw [wordAt _ (by omega) (by omega)];exact amount
  · rw [count,book.count]
  · rw [wordAt _ (by omega) (by omega),book.aggregate]
  · rw [wordAt _ (by omega) (by omega)];exact retained
  · rw [wordAt _ (by omega) (by omega),book.margin]
  · rw [wordAt _ (by omega) (by omega),book.execution]
  · rw [wordAt _ (by omega) (by omega),book.nonce]
  · intro j ge off away
    exact (written.receipt.kept j (by rw [book.level];exact ge) away).trans (book.keep j off)

theorem committed (op : run m r p ix k x i ma old msg prior total done s = .ok () t) :
    Final s t m r p i ma rec old raw msg rt actor prior total done :=
  readback h (receipt h op)

end Program.PlacementIndividualBookFinal
