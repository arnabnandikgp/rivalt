import GovernReport

namespace Program.GovernEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernRoute GovernCheck
open OwnerPair (message program)
open GovernRisk
open GovernWords
open GovernWrites
open GovernReport EventBuffer

/-! Build the 81-byte event and its single descriptor. The clock
allocates another 40 bytes below the 104-byte frame. -/

def beginEvent (p : Ptr) : SolanaM Unit := do
  let e := p+16
  storeU64 p 0 e
  storeU64 p 8 81
  storeU64 e 0 0x0c421b9c39f113d8
  storeU8 e 8 7
  storeU64 e 9 (← getClockSlot)

def counters (p mp sp ap rev : Ptr) : SolanaM Unit := do
  let e := p+16
  memcpy (e+17) (mp+10) 36
  storeU64 e 53 rev
  storeU64 e 61 (← loadU64 sp 42)
  storeU64 e 69 (← loadU64 ap 230)

def rates (p mp : Ptr) (prev : UInt16) : SolanaM Unit := do
  let e := p+16
  storeU16 e 77 prev
  storeU16 e 79 (← loadU16 mp 81)
  sysLogData p 1

theorem parts (mp sp ap rev : Ptr) (prev : UInt16) :
    Govern.event mp sp ap rev prev = (do
      let p ← stackAlloc 104
      beginEvent p
      counters p mp sp ap rev
      rates p mp prev : SolanaM Unit) := by
  simp only [beginEvent,counters,GovernRole.assoc]
  rfl

def startBytes (p slot : Ptr) :=
  descriptor p 81 ++ [216,19,241,57,156,27,66,12,7] ++ encode 8 slot.toNat

def middle (p slot : Ptr) (m : Raw) (rev n q : Ptr) :=
  startBytes p slot ++ (field m 10 32 ++ field m 42 4) ++
    encode 8 rev.toNat ++ encode 8 n.toNat ++ encode 8 q.toNat

theorem headerSize (p slot : Ptr) : (startBytes p slot).length = 33 := by
  simp [startBytes,descriptor,width]

theorem idSize (m : Raw) (ms : m.data.length = 83) :
    (field m 10 32 ++ field m 42 4).length = 36 := by simp [field,ms]

theorem middleSize (p slot : Ptr) (m : Raw) (rev n q : Ptr) (ms : m.data.length = 83) :
    (middle p slot m rev n q).length = 93 := by
  simp [middle,headerSize,field,ms,width]

variable {s t : SvmState} {mp sp ap p : Ptr} {m : Raw} {n q : UInt64} {prev v : UInt16}

theorem began (input : Inputs s mp sp ap m n q prev v) :
    ∃ p t, stackAlloc 104 s = .ok p {s with stackSp := p} ∧
      beginEvent p {s with stackSp := p} = .ok () t ∧ Sized 104 s t p (startBytes p s.slot) := by
  let p := s.stackSp-104
  let e := p+16
  have room := input.room
  have lev : p.toNat+104 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 104 ≤ _;omega),show (104:Ptr).toNat = 104 by rfl]
    omega
  have b0 := startAt 104 s p (by omega)
  have b1 := wide b0 p e (by simp) (by decide)
  have b2 := wide b1 (p+8) 81 (by simp [width]) (by simp [width])
  have b3 := wide b2 e 0x0c421b9c39f113d8 (by simp [width,e]) (by simp [width])
  have b4 := single b3 (e+8) 7 (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  obtain ⟨clk,b5⟩ := clockAt (cap := 104) input.room input.below input.align
    (by decide) (by decide) b4 lev (by simp [width])
  have b6 := wide b5 (e+9) s.slot (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  let h := ((({s with stackSp := p}.writeU64 p e).writeU64 (p+8) 81).writeU64 e
    0x0c421b9c39f113d8).writeU8 (e+8) 7
  let post := (OwnerClock.stamp h).writeU64 (e+9) s.slot
  refine ⟨p,post,rfl,?_,?_⟩
  · change getClockSlot h = .ok s.slot (OwnerClock.stamp h) at clk
    unfold h e at clk
    simp only [beginEvent,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,storeU8,rawStoreU8,
      UInt64.add_zero,clk]
    rfl
  · simp only [startBytes,descriptor,List.nil_append,List.append_assoc] at b6 ⊢
    exact b6

theorem values (input : Inputs s mp sp ap m n q prev v) (rev : Ptr)
    (b : Sized 104 s t p (startBytes p s.slot)) :
    ∃ u, counters p mp sp ap rev t = .ok () u ∧ Sized 104 s u p (middle p s.slot m rev n q) := by
  let e := p+16
  have pos : (mp+10).toNat = mp.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10)
    (by have := input.bound; omega)
  have above := input.above
  obtain ⟨cp,b1⟩ := copyAt b input.identity (by omega) (e+17) 36
    (by rw [headerSize];simp [e,UInt64.add_assoc]) (idSize _ input.ms) (by decide)
    (by rw [headerSize];decide)
  have b2 := wide b1 (e+53) rev
    (by rw [List.length_append,headerSize,idSize _ input.ms];simp [e,UInt64.add_assoc])
    (by rw [List.length_append,headerSize,idSize _ input.ms];decide)
  have state := (original b2 _ input.state.above input.state.fits).trans input.state.value
  have b3 := wide b2 (e+61) n
    (by simp [headerSize,field,input.ms,width,e,UInt64.add_assoc])
    (by simp [headerSize,field,input.ms,width])
  have risk := (original b3 _ input.risk.above input.risk.fits).trans input.risk.value
  have b4 := wide b3 (e+69) q
    (by simp [headerSize,field,input.ms,width,e,UInt64.add_assoc])
    (by simp [headerSize,field,input.ms,width])
  refine ⟨_,?_,b4⟩
  unfold e at cp state risk
  simp only [counters,Bind.bind,SolanaM.bind,cp,storeU64,rawStoreU64,loadU64,rawLoadU64,state,risk]
  rfl

structure Emits (s post : SvmState) (event : Bytes) : Prop where
  trace : traceOf post = traceOf (OwnerTriple.logged s [event])
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → post.mem x = s.mem x

theorem postedRates (input : Inputs s mp sp ap m n q prev v) (rev : Ptr)
    (b : Sized 104 s t p (middle p s.slot m rev n q)) :
    let event := notify s.slot.toNat m rev n q v.toNat
    ∃ u, rates p mp prev t = .ok () u ∧ Emits s u event := by
  let e := p+16
  have len := middleSize p s.slot m rev n q input.ms
  have b1 := half b (e+77) prev (by rw [len];simp [e,UInt64.add_assoc]) (by omega)
  have fit := input.bound
  have above := input.above
  have pos : (mp+81).toNat = mp.toNat+81 := u64_add_ofNat_toNat_noWrap (k := 81) (by omega)
  have off : (mp+81+1).toNat = (mp+81).toNat+1 := u64_add_ofNat_toNat_noWrap (k := 1) (by omega)
  have actual : (t.writeU16 (e+77) prev).readU16 (mp+81) = v := by
    rw [← input.after,SvmState.readU16,SvmState.readU16,b1.keeps _ (by omega),b1.keeps _ (by omega)]
  have b2 := half b1 (e+79) v
    (by rw [List.length_append,width,len];simp [e,UInt64.add_assoc])
    (by rw [List.length_append,width];omega)
  let u := (t.writeU16 (e+77) prev).writeU16 (e+79) v
  let event := notify s.slot.toNat m rev n q v.toNat
  have frame : Sized 104 s u p (descriptor p 81 ++ event) := by
    simp only [middle,startBytes,notify,event,input.before,List.append_assoc] at b2 ⊢
    exact b2
  have logged := finishAt 81 (by decide) frame (by simp [event,notify,field,input.ms,width])
  refine ⟨_,?_,OwnerEmit.loggedTrace _ frame.trace,frame.keeps⟩
  unfold e at actual
  simp only [rates,Bind.bind,SolanaM.bind,storeU16,rawStoreU16,loadU16,rawLoadU16,actual]
  exact logged

theorem emitted (input : Inputs s mp sp ap m n q prev v) (rev : Ptr) :
    ∃ u, Govern.event mp sp ap rev prev s = .ok () u ∧
      Emits s u (notify s.slot.toNat m rev n q v.toNat) := by
  obtain ⟨p,t,alloc,first,b⟩ := began input
  obtain ⟨u,second,buf⟩ := values input rev b
  obtain ⟨post,endStep,h⟩ := postedRates input rev buf
  refine ⟨post,?_,h⟩
  simp only [parts,Bind.bind,SolanaM.bind,alloc,first,second,endStep]

end Program.GovernEmit
