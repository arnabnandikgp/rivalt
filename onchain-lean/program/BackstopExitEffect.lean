import BackstopExitSpace
import BackstopExitAuthority

namespace Program.BackstopExitEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BackstopExitSpace (Sources Layout sources)
open BackstopExitWrite (fields)
open GovernInput (Frame)
open CollectSequence (bind)
open MakerClock (ptr start stamp)
open GovernProof (Success)

/-- Frame for the whole handler. The 17 bytes consist of two changed
words separated by the preserved active flag. -/
structure Written (s t : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  data : BytesAt t (dataPtr q.c) (updated rt.now f.capacity.raw)
  margin : BytesAt t (dataPtr q.m) f.margin.raw.data
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    ¬inSpanNat (dataPtr q.c+110) 17 j → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s [payload rt f])

theorem receipt (fr : Frame s t 264) (im : Sources t q f)
    (save : FundChunk.Chunk t u (dataPtr q.c+110) 17 (fields rt.now f.capacity.raw))
    (post : BytesAt u (dataPtr q.c) (updated rt.now f.capacity.raw))
    (ev : GovernEmit.Emits u v (payload rt f)) : Written s v q rt f := by
  have level := fr.level
  have hi := im.cap.image.fits
  have size := im.fit
  have entry : (dataPtr q.c+110).toNat = (dataPtr q.c).toNat+110 :=
    u64_add_ofNat_toNat_noWrap (k:=110) (by omega)
  have ma := save.keep im.root.image (.inr (by have := im.layout.before;omega))
  refine ⟨BankFundMeta.keep post ?_,BankFundMeta.keep ma ?_,?_,
    ev.trace.trans (OwnerEmit.loggedTrace _ (save.write.quiet.trans fr.trace))⟩
  · intro j left _
    exact ev.keep _ (by rw [save.level];exact Nat.le_trans im.cap.above left)
  · intro j left _
    exact ev.keep _ (by rw [save.level];exact Nat.le_trans im.root.above left)
  · intro j high off
    rw [ev.keep _ (by rw [save.level];omega),save.frame j off,fr.keep j high]

variable {now : Ptr}

theorem changed (fr : Frame s t 264) (im : Sources t q f)
    (room : 240 ≤ t.stackSp.toNat) (time : now.toBitVec.toInt = rt.now)
    (ok : allowed rt.now f.capacity.raw) :
    ∃ v, BackstopExit.change (dataPtr q.m) (dataPtr q.c) (keyPtr q.c) now t = .ok () v ∧
      Written s v q rt f := by
  obtain ⟨u,write,save,post⟩ := BackstopExitWrite.written (now:=now) im.cap.image im.fit
    (by rw [time];exact ok)
  rw [time] at save post
  obtain ⟨v,op,ev⟩ := BackstopExitSpace.logged (rt:=rt) im room save post
  refine ⟨v,(BackstopExitWrite.guardIff im.cap.image im.fit _ _).mpr ?_,
    receipt fr im save post ev⟩
  exact ⟨by rw [time];exact ok,u,write,op⟩

structure Ready (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  im : Images s q rt f
  head : header rt f
  layout : Layout q f
  room : 504 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  clock : s.unixTimestamp.toBitVec.toInt = rt.now
  service : BackstopExitAuthority.Responses s q rt f

variable (h : Ready s q rt f)
include h

theorem request (pre : Frame s t 224) :
    (Success (BackstopExit.request q.m q.c t) ↔ allowed rt.now f.capacity.raw) ∧
    (∀ v, BackstopExit.request q.m q.c t = .ok () v → Written s v q rt f) := by
  have room := h.room
  have low := h.im.low
  have level := pre.level
  have aligned := h.aligned
  have same : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst pre.trace
  have clk : StartGrant.Clock t rt.now :=
    ⟨by omega,by omega,by omega,by rw [same];exact h.clock⟩
  obtain ⟨call,frame,time⟩ := StartGrant.read clk
  have alloc : stackAlloc 40 t = .ok (ptr t) (start t) := rfl
  have check : Owner.check ((0:Ptr) == 0) (stamp t) = .ok () (stamp t) := rfl
  have load : loadU64 (ptr t) 32 (stamp t) = .ok ((stamp t).readU64 (ptr t+32)) (stamp t) := rfl
  rw [BackstopExit.request,bind alloc,bind call,bind check,bind load]
  have fr : Frame s (stamp t) 264 := GovernInput.compose pre frame
  have im := sources h.im h.head h.layout fr
  have done := changed fr im (by have := fr.level;omega) time
  have legal : ∀ v, BackstopExit.change (dataPtr q.m) (dataPtr q.c) (keyPtr q.c)
      ((stamp t).readU64 (ptr t+32)) (stamp t) = .ok () v → allowed rt.now f.capacity.raw := by
    intro v op
    rw [←time]
    exact ((BackstopExitWrite.guardIff im.cap.image im.fit _ _).mp op).1
  constructor
  · constructor
    · rintro ⟨v,op⟩
      exact legal v op
    · intro ok
      obtain ⟨v,op,_⟩ := done ok
      exact ⟨v,op⟩
  · intro v op
    obtain ⟨u,step,written⟩ := done (legal v op)
    rw [op] at step
    cases step
    exact written

end Program.BackstopExitEffect
