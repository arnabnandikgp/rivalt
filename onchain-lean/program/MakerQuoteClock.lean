import MakerQuoteMeta

namespace Program.MakerQuoteClock
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerClock (ptr stamp start)
open GovernInput (Frame)
open MakerQuoteReply (Returned)
variable {s t u : SvmState} {p a ix clk code : Ptr} {b r : Raw} {msg : Bytes} {e : MakerRule.Env}

structure Context (s : SvmState) (p a ix : Ptr) (b r : Raw) (msg : Bytes) (e : MakerRule.Env) : Prop where
  input : MakerQuoteInput.Input s p a ix b r msg
  above : s.stackSp.toNat ≤ p.toNat
  high : s.stackSp.toNat ≤ a.toNat
  room : 208 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  slot : s.slot = e.slot
  time : s.unixTimestamp.toBitVec.toInt = e.unix

theorem returned {n : Nat} (fr : Frame s t n) (caller : t.callerProgramId = s.callerProgramId)
    (out : Returned t u msg) : Returned s u msg := by
  have h := out.1
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq,caller] at h tr
  refine ⟨?_,out.2.1.trans caller,?_⟩
  · simp only [traceOf,Prod.mk.injEq]
    grind
  · intro j hj
    have := fr.level
    exact (out.2.2 j (by omega)).trans (fr.keep j hj)

theorem clock (h : Context s p a ix b r msg e) :
    getClock (ptr s) (start s) = .ok 0 (stamp s) ∧ Frame s (stamp s) 40 ∧
    ObserveTime.Values (stamp s) (ptr s) ⟨e.slot.toNat,e.unix⟩ ∧
    MakerQuoteInput.Input (stamp s) p a ix b r msg := by
  have room := h.room
  have level : (ptr s).toNat+40 = s.stackSp.toNat := by
    unfold ptr
    rw [u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega
  have place : ObserveTime.Place (ptr s) := by
    have bound := h.below
    have fit := s.stackSp.toNat_lt
    have := h.aligned
    exact ⟨by intro z;rw [z] at level;change 0+40 = _ at level;omega,by omega,by omega,by omega⟩
  obtain ⟨call,result⟩ := ObserveTime.read (s := start s) (c := ⟨e.slot.toNat,e.unix⟩)
    place (congrArg UInt64.toNat h.slot) h.time
  have sp : (stamp s).stackSp = ptr s := result.sp
  have fr : Frame s (stamp s) 40 :=
    ⟨by rw [sp,level],fun j hi => result.keep _ (by omega),result.quiet⟩
  have hi := h.input.args.above
  have keep := GovernInput.below fr
  have height := fr.level
  exact ⟨call,fr,result.data,OwnerScratch.keepInput h.input.book h.above keep,
    OwnerScratch.keepInput h.input.price h.high keep,
    ⟨OwnerScratch.keepInput h.input.args.image hi keep,by omega⟩,h.input.size,
    h.input.priceSize,h.input.width,by omega⟩

theorem run (call : getClock (ptr s) (start s) = .ok 0 t) :
    MakerQuote.read p a ix s = (do
      MakerQuoteMeta.identity p ix
      MakerQuoteMeta.check p a ix (ptr s)
      MakerQuote.calculate (p+190) a ix : SolanaM Unit) t := by
  have alloc : stackAlloc 40 s = .ok (ptr s) (start s) := rfl
  rw [MakerQuote.read,MakerClock.bind alloc,MakerClock.bind call,
    MakerClock.bind (show Owner.check (0 == (0:Ptr)) t = .ok () t by rfl)]
  simp only [MakerQuoteMeta.identity,MakerQuoteMeta.check,MakerQuoteTime.fresh,GovernRole.assoc]

end Program.MakerQuoteClock
