import CrossDeficitScope
import CrossDeficitWire

namespace Program.CrossDeficitCounters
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
open CrossDeficitPlan (step sequence)
open CollectSequence (bind)
open FundChunk (Chunk)
variable {s t : SvmState} {p q d : Ptr}

structure Input (s : SvmState) (p q : Ptr) (b : Bundle) : Prop where
  margin : BytesAt s p b.ma.raw.data
  session : BytesAt s q b.s.raw.data
  wide : 162 ≤ b.ma.raw.data.length
  size : 103 ≤ b.s.raw.data.length

theorem request (h : Input s p q b) (msg : BytesAt s d ix) (len : 24 ≤ ix.length) :
    CrossDeficitAccounts.checkStep p q d s = .ok () t ↔ guardStep b ix ∧ t = s := by
  have := h.size
  have := h.wide
  have sid : s.readU64 (q+90) = word b.s.raw 90 := OwnerRead.wordAt h.session 90 (by omega)
  have rev : s.readU64 (p+101) = word b.ma.raw 101 := OwnerRead.wordAt h.margin 101 (by omega)
  have ixStep : (s.readU64 (d+8)).toNat = Wire.read ix 8 8 := read64 msg 8 (by omega)
  have ixRev : (s.readU64 (d+16)).toNat = Wire.read ix 16 8 := read64 msg 16 (by omega)
  rw [CrossDeficitAccounts.checkStep,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),sid,rev,require_ok_iff,
    Bool.and_eq_true,beq_iff_eq,beq_iff_eq,← UInt64.toNat_inj,← UInt64.toNat_inj,ixStep,ixRev]

abbrev room (b : Bundle) := step b < 2^64 ∧ sequence b < 2^64

structure Raised (s t : SvmState) (p q : Ptr) (b : Bundle) : Prop where
  session : BytesAt t (q+90) (encode 8 (step b))
  margin : BytesAt t (p+101) (encode 8 (sequence b))
  frame : ∀ j, ¬inSpanNat (p+101) 8 j → ¬inSpanNat (q+90) 8 j → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  trace : traceOf t = traceOf s

theorem moved (h : Input s p q b) (apart : p.toNat+b.ma.raw.data.length ≤ q.toNat)
    (ok : room b) :
    ∃ t, CrossDeficit.advance q p s = .ok () t ∧ Raised s t p q b := by
  have := h.size
  have := h.wide
  have := h.margin.fits
  have := h.session.fits
  have sid : s.readU64 (q+90) = word b.s.raw 90 := OwnerRead.wordAt h.session 90 (by omega)
  have rev : s.readU64 (p+101) = word b.ma.raw 101 := OwnerRead.wordAt h.margin 101 (by omega)
  have session : (q+90).toNat = q.toNat+90 := u64_add_ofNat_toNat_noWrap (k:=90) (by omega)
  have margin : (p+101).toNat = p.toNat+101 := u64_add_ofNat_toNat_noWrap (k:=101) (by omega)
  have one := FundChunk.word s (q+90) (word b.s.raw 90+1) (by omega)
  let u := s.writeU64 (q+90) (word b.s.raw 90+1)
  have two := FundChunk.word u (p+101) (word b.ma.raw 101+1) (by omega)
  have stepOk : (word b.s.raw 90+1).toNat = step b := by
    rw [UInt64.toNat_add,UInt64.toNat_one]
    exact Nat.mod_eq_of_lt ok.1
  have seqOk : (word b.ma.raw 101+1).toNat = sequence b := by
    rw [UInt64.toNat_add,UInt64.toNat_one]
    exact Nat.mod_eq_of_lt ok.2
  rw [stepOk] at one
  rw [seqOk] at two
  refine ⟨u.writeU64 (p+101) (word b.ma.raw 101+1),?_,two.keep one.write.data (.inl (by omega)),
    two.write.data,fun j m a => (two.frame j m).trans (one.frame j a),
    two.level.trans one.level,two.write.quiet.trans one.write.quiet⟩
  rw [CrossDeficit.advance,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),sid,rev,
    bind_ok_iff,OwnerContext.one]
  refine ⟨s,(require_ok_iff ..).mpr ⟨?_,rfl⟩,rfl⟩
  rw [Bool.and_eq_true,bne_iff_ne,bne_iff_ne,DefaultPendingPolicy.room,DefaultPendingPolicy.room]
  exact ok

theorem effect (h : Input s p q b) (apart : p.toNat+b.ma.raw.data.length ≤ q.toNat) :
    ((∃ t, CrossDeficit.advance q p s = .ok () t) ↔ room b) ∧
    (∀ t, CrossDeficit.advance q p s = .ok () t → Raised s t p q b) := by
  have := h.size
  have := h.wide
  have sid : s.readU64 (q+90) = word b.s.raw 90 := OwnerRead.wordAt h.session 90 (by omega)
  have rev : s.readU64 (p+101) = word b.ma.raw 101 := OwnerRead.wordAt h.margin 101 (by omega)
  have sound (t : SvmState) (op : CrossDeficit.advance q p s = .ok () t) : room b := by
    rw [CrossDeficit.advance,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),sid,rev,
      bind_ok_iff,OwnerContext.one] at op
    obtain ⟨_,test,_⟩ := op
    rw [require_ok_iff,Bool.and_eq_true,bne_iff_ne,bne_iff_ne,DefaultPendingPolicy.room,
      DefaultPendingPolicy.room] at test
    exact test.1
  refine ⟨⟨fun ⟨t,op⟩ => sound t op,fun ok => ?_⟩,fun t op => ?_⟩
  · obtain ⟨t,op,_⟩ := moved h apart ok
    exact ⟨t,op⟩
  · obtain ⟨u,call,raised⟩ := moved h apart (sound _ op)
    rw [call] at op
    cases op
    exact raised

end Program.CrossDeficitCounters
