import ObserveFields

namespace Program.ObserveEmit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveFields EventBuffer

theorem readField {cap : Nat} {s t : SvmState} {p ap : Ptr} {xs : Bytes} {a : Raw}
    (b : Sized cap s t p xs) (im : BytesAt s ap a.data) (above : s.stackSp.toNat ≤ ap.toNat)
    (i : Nat) (room : i+8 ≤ a.data.length) (dst : Ptr) (pos : dst = p+UInt64.ofNat xs.length)
    (fit : xs.length+8 ≤ cap) :
    Sized cap s (t.writeU64 dst (t.readU64 (ap+UInt64.ofNat i))) p (xs ++ field a i 8) := by
  have size := im.fits
  have off : (ap+UInt64.ofNat i).toNat = ap.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  obtain ⟨src,len⟩ := RegisterWrite.slice im i 8 room (by decide)
  have stored := wide b dst (t.readU64 (ap+UInt64.ofNat i)) pos fit
  have bytes : encode 8 (t.readU64 (ap+UInt64.ofNat i)).toNat = field a i 8 := by
    rw [original b _ (by omega) (by omega),ObserveRiskWrite.load64 src len]
  rw [bytes] at stored
  exact stored

def payload (r : Raw) (slot : Nat) :=
  encode 8 0x24fc1f6a65fc03f0 ++ [7] ++ field r 11 32 ++ field r 75 60 ++
    encode 8 slot ++ field r 135 32 ++ field r 169 8 ++ field r 230 8 ++ field r 214 8

theorem event {r a m st f : Raw} {seq : UInt64} (h : Fields r a m st f seq) (slot : Nat) :
    payload r slot = Observation.event slot a m st f seq := by
  simp only [payload,h.domain,h.source,h.price,h.terms,h.number,h.funding,ObserveProject.first,
    Observation.event,List.append_assoc]
  rfl

theorem emit {s : SvmState} {ap clock : Ptr} {r : Raw} {slot : Nat}
    (im : BytesAt s ap r.data) (sz : r.data.length = 243)
    (above : s.stackSp.toNat ≤ ap.toNat) (room : 184 ≤ s.stackSp.toNat)
    (clk : s.stackSp.toNat ≤ clock.toNat) (fits : clock.toNat+8 ≤ 2^64)
    (value : (s.readU64 clock).toNat = slot) :
    ∃ post, Observe.emitRisk ap clock s = .ok () post ∧ GovernEmit.Emits s post (payload r slot) := by
  let p := s.stackSp-184
  let e := p+16
  have lev : p.toNat+184 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by exact room),show (184:Ptr).toNat = 184 by rfl]
    omega
  have b0 := startAt 184 s p (by omega)
  have b1 := wide b0 p e (by simp) (by decide)
  have b2 := wide b1 (p+8) 165 (by simp [width]) (by simp [width])
  have b3 := wide b2 e 0x24fc1f6a65fc03f0 (by simp [width,e]) (by simp [width])
  have b4 := single b3 (e+8) 7 (by simp [width,e,UInt64.add_assoc]) (by simp [width])
  have bound := im.fits
  have high (i : Nat) (h : i < 243) : s.stackSp.toNat ≤ (ap+UInt64.ofNat i).toNat := by
    rw [u64_add_ofNat_toNat_noWrap (by omega)];omega
  obtain ⟨dom,ld⟩ := RegisterWrite.slice im 11 32 (by omega) (by decide)
  obtain ⟨key,lk⟩ := RegisterWrite.slice im 75 60 (by omega) (by decide)
  obtain ⟨price,lp⟩ := RegisterWrite.slice im 135 32 (by omega) (by decide)
  obtain ⟨cp1,b5⟩ := copyAt b4 dom (high _ (by decide)) (e+9) 32
    (by simp [width,e,UInt64.add_assoc]) ld (by decide) (by simp [width])
  obtain ⟨cp2,b6⟩ := copyAt b5 key (high _ (by decide)) (e+41) 60
    (by simp [width,e,UInt64.add_assoc,ld]) lk (by decide) (by simp [width,ld])
  have b7 := wide b6 (e+101) (s.readU64 clock)
    (by simp [width,e,UInt64.add_assoc,ld,lk]) (by simp [width,ld,lk])
  have time := original b6 clock clk fits
  obtain ⟨cp3,b8⟩ := copyAt b7 price (high _ (by decide)) (e+109) 32
    (by simp [width,e,UInt64.add_assoc,ld,lk]) lp (by decide) (by simp [width,ld,lk])
  have b9 := readField b8 im above 169 (by omega) (e+141)
    (by simp [width,e,UInt64.add_assoc,field,sz]) (by simp [width,field,sz])
  have b10 := readField b9 im above 230 (by omega) (e+149)
    (by simp [width,e,UInt64.add_assoc,field,sz]) (by simp [width,field,sz])
  have b11 := readField b10 im above 214 (by omega) (e+157)
    (by simp [width,e,UInt64.add_assoc,field,sz]) (by simp [width,field,sz])
  have eq : ([] ++ encode 8 e.toNat ++ encode 8 (165:Ptr).toNat ++
      encode 8 (0x24fc1f6a65fc03f0:Ptr).toNat ++ [7] ++ field r 11 32 ++ field r 75 60 ++
      encode 8 (s.readU64 clock).toNat ++ field r 135 32 ++ field r 169 8 ++
      field r 230 8 ++ field r 214 8) = descriptor p 165 ++ payload r slot := by
    simp only [value,descriptor,payload,List.nil_append,List.append_assoc];rfl
  rw [eq] at b11
  have frame := b11
  have logged := finishAt 165 (by decide) frame (by simp [payload,width,field,sz])
  refine ⟨_,?_,OwnerEmit.loggedTrace _ frame.trace,frame.keeps⟩
  have alloc : stackAlloc 184 s = .ok p {s with stackSp := p} := rfl
  unfold e at cp1 cp2 cp3 time
  simp only [show UInt64.ofNat 11 = 11 by rfl,
    show UInt64.ofNat 75 = 75 by rfl,
    show UInt64.ofNat 135 = 135 by rfl] at cp1 cp2 cp3 time
  simp only [Observe.emitRisk,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU64,rawStoreU64,
    storeU8,rawStoreU8,UInt64.add_zero,UInt64.zero_add,cp1,cp2,loadU64,rawLoadU64,time,cp3]
  exact logged

end Program.ObserveEmit
