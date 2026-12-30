import OwnerImage

/-! Address validation writes scratch space below the program input.
Only the size and destination of the runtime response are used. -/
namespace Program.OwnerScratch
open LeanSVM LeanSVM.Verify Venue Wire CashWire

theorem stackKept (s : SvmState) (p : Ptr) (bytes : Bytes) :
    (s.writeBytes p bytes).stackSp = s.stackSp := by
  induction bytes generalizing s p with
  | nil => rfl
  | cons b rest ih =>
    rw [SvmState.writeBytes,ih]
    rfl

theorem returned (s t : SvmState) (out : Ptr)
    (bytes : Bytes) (width : bytes.length = 32) (valid : Bool)
    (done : (if valid then
             if out == 0 then SvmStep.err Err.invalidInstructionData s
             else .ok 0 (s.writeBytes out bytes)
           else .ok 1 s) = SvmStep.ok (0:UInt64) t) :
    ∃ response : Bytes, response.length = 32 ∧ t = s.writeBytes out response := by
  cases valid
  · simp at done
  · simp only [ite_true] at done
    split at done
    · contradiction
    · cases done; exact ⟨_,width,rfl⟩

theorem addressResult (s t : SvmState) (buf n pid out : Ptr)
    (ok : createProgramAddress buf n pid out s = .ok 0 t) :
    ∃ bytes : Bytes, bytes.length = 32 ∧ t = s.writeBytes out bytes := by
  unfold createProgramAddress sysCreateProgramAddress at ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  · next data _ =>
    let value := data ++ s.readBytes pid 32 ++ pdaMarkerBytes
    exact returned s t out (Sha256.hash value) (Sha256.hash_length value)
      (Ed25519.isOffCurveBytes (Sha256.hash value)) ok

structure Below (s t : SvmState) (buf : Ptr) : Prop where
  sp : t.stackSp = buf
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → t.mem x = s.mem x

theorem writeWord {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (off value : Ptr) (room : buf.toNat + off.toNat + 8 ≤ s.stackSp.toNat) :
    Below s (t.writeU64 (buf+off) value) buf := by
  have fits := s.stackSp.toNat_lt
  have atPtr : (buf+off).toNat = buf.toNat + off.toNat :=
    u64_add_toNat_noWrap (by omega)
  refine ⟨pre.sp,?_⟩
  intro p hi
  rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
  exact pre.keep p hi

def pair (s : SvmState) (buf off value n : Ptr) : SvmState :=
  (s.writeU64 (buf+off) value).writeU64 (buf+(off+8)) n

theorem writePair {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (off value n : Ptr) (room : buf.toNat + off.toNat + 16 ≤ s.stackSp.toNat) :
    Below s (pair t buf off value n) buf := by
  have fits := s.stackSp.toNat_lt
  have next : (off+8).toNat = off.toNat + 8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  exact writeWord (writeWord pre _ _ (by omega)) _ _ (by omega)

theorem addressKeep {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (n pid off : Ptr) (room : buf.toNat + off.toNat + 32 ≤ s.stackSp.toNat)
    (u : SvmState) (ok : createProgramAddress buf n pid (buf+off) t = .ok 0 u) :
    Below s u buf := by
  obtain ⟨bytes,width,rfl⟩ := addressResult _ _ _ _ _ _ ok
  have fits := s.stackSp.toNat_lt
  have atPtr : (buf+off).toNat = buf.toNat + off.toNat :=
    u64_add_toNat_noWrap (by omega)
  refine ⟨(stackKept ..).trans pre.sp,?_⟩
  intro p hi
  rw [SvmState.writeBytes_mem_outside _ _ _ _ (by omega) (by omega)]
  exact pre.keep p hi

def checkKey (buf n pid off key : Ptr) : SolanaM Unit := do
  Owner.check ((← createProgramAddress buf n pid (buf+off)) == 0)
  requireKeyEq (buf+off) key

theorem checkKeyKeep {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (n pid off key : Ptr) (room : buf.toNat + off.toNat + 32 ≤ s.stackSp.toNat)
    (u : SvmState) (ok : checkKey buf n pid off key t = .ok () u) :
    Below s u buf := by
  rw [checkKey,bind_ok_iff] at ok
  obtain ⟨code,w,created,rest⟩ := ok
  simp only [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,beq_iff_eq,requireKeyEq_ok_iff] at rest
  obtain ⟨v,⟨rfl,rfl⟩,_,rfl⟩ := rest
  exact addressKeep pre n pid off room _ created

def marginArgs (s : SvmState) (owner acc : Ptr) : SvmState :=
  let buf := s.stackSp-104
  let a := AccountView.dataPtr acc
  let init := {s with stackSp := buf}
  let t := init.writeU64 (buf+64) 0x6e696772616d
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (AccountView.keyPtr owner) 32
  let t := pair t buf 32 (a+74) 4
  pair t buf 48 (a+9) 1

def marketArgs (s : SvmState) (market : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let a := AccountView.dataPtr market
  let init := {s with stackSp := buf}
  let t := init.writeU64 (buf+48) 0x74656b72616d
  let t := pair t buf 0 (buf+48) 6
  let t := pair t buf 16 (a+42) 4
  pair t buf 32 (a+9) 1

theorem marginSetup (s : SvmState) (owner acc : Ptr) (fits : 104 ≤ s.stackSp.toNat) :
    Below s (marginArgs s owner acc) (s.stackSp-104) ∧
    (s.stackSp-104).toNat + (72:Ptr).toNat + 32 ≤ s.stackSp.toNat := by
  let buf := s.stackSp-104
  let a := AccountView.dataPtr acc
  let init := {s with stackSp := buf}
  have sp : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact fits),show (104:UInt64).toNat = 104 by rfl]; omega
  have start : Below s init buf := ⟨rfl,fun _ _ => rfl⟩
  have p0 := writeWord start 64 0x6e696772616d (by change buf.toNat+64+8 ≤ _; omega)
  have p1 := writePair p0 0 (buf+64) 6 (by change buf.toNat+0+16 ≤ _; omega)
  have p2 := writePair p1 16 (AccountView.keyPtr owner) 32 (by change buf.toNat+16+16 ≤ _; omega)
  have p3 := writePair p2 32 (a+74) 4 (by change buf.toNat+32+16 ≤ _; omega)
  have p4 := writePair p3 48 (a+9) 1 (by change buf.toNat+48+16 ≤ _; omega)
  exact ⟨p4,by change buf.toNat+72+32 ≤ _; omega⟩

theorem marginFrame (s t : SvmState) (owner acc pid : Ptr)
    (fits : 104 ≤ s.stackSp.toNat)
    (ok : OwnerEntry.marginAddress owner acc pid s = .ok () t) :
    Below s t (s.stackSp-104) := by
  obtain ⟨pre,room⟩ := marginSetup s owner acc fits
  exact checkKeyKeep pre 4 pid 72 (AccountView.keyPtr acc) room t ok

theorem marketSetup (s : SvmState) (market : Ptr) (fits : 88 ≤ s.stackSp.toNat) :
    Below s (marketArgs s market) (s.stackSp-88) ∧
    (s.stackSp-88).toNat + (56:Ptr).toNat + 32 ≤ s.stackSp.toNat := by
  let buf := s.stackSp-88
  let a := AccountView.dataPtr market
  let init := {s with stackSp := buf}
  have sp : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact fits),show (88:UInt64).toNat = 88 by rfl]; omega
  have start : Below s init buf := ⟨rfl,fun _ _ => rfl⟩
  have p0 := writeWord start 48 0x74656b72616d (by change buf.toNat+48+8 ≤ _; omega)
  have p1 := writePair p0 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _; omega)
  have p2 := writePair p1 16 (a+42) 4 (by change buf.toNat+16+16 ≤ _; omega)
  have p3 := writePair p2 32 (a+9) 1 (by change buf.toNat+32+16 ≤ _; omega)
  exact ⟨p3,by change buf.toNat+56+32 ≤ _; omega⟩

theorem marketFrame (s t : SvmState) (market pid : Ptr)
    (fits : 88 ≤ s.stackSp.toNat)
    (ok : OwnerContext.address market pid s = .ok () t) :
    Below s t (s.stackSp-88) := by
  obtain ⟨pre,room⟩ := marketSetup s market fits
  exact checkKeyKeep pre 3 pid 56 (AccountView.keyPtr market) room t ok

theorem keepInput {s t : SvmState} {p buf : Ptr} {data : Bytes}
    (before : OwnerImage.BytesAt s p data) (above : s.stackSp.toNat ≤ p.toNat)
    (frame : Below s t buf) : OwnerImage.BytesAt t p data := by
  refine ⟨before.fits,?_⟩
  intro i hi
  rw [frame.keep _ ?_,before.data i hi]
  have fit := before.fits
  rw [u64_add_ofNat_toNat_noWrap (by omega)]
  omega

theorem entry {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    (hv : ValidSerializedInput s input specs (OwnerEntry.wireLength s input specs))
    (sizeIx : 8 ≤ OwnerEntry.wireLength s input specs) (len : specs.length = 3)
    (ix : OwnerImage.BytesAt s (afterAccsPtr input specs + 8) [116,223,191,72,63,82,23,90])
    (raw listed : Raw) (size : raw.data.length = 1698) (terms : listed.data.length = 83)
    (sorted : (Membership.slots raw).Pairwise Membership.before)
    (space : 192 ≤ s.stackSp.toNat)
    (aboveM : s.stackSp.toNat ≤ (OwnerEntry.parent input specs).toNat)
    (aboveA : s.stackSp.toNat ≤ (AccountView.dataPtr (accPtr input specs 2)).toNat)
    (margin : OwnerImage.BytesAt s (OwnerEntry.parent input specs) raw.data)
    (market : OwnerImage.BytesAt s (AccountView.dataPtr (accPtr input specs 2)) listed.data) :
    GovernProof.Success (Owner.entry input s) ↔
      (∃ t u, OwnerEntry.Accounts s input specs t u) ∧
      ∃ out, Membership.update raw (UInt32.ofNat (Wire.read listed.data 42 4)) = some out := by
  apply OwnerImage.entry hv sizeIx len ix raw listed size terms sorted
  intro t u acc
  have m := marginFrame s t _ _ _ (by omega) acc.1.2.2.2.1
  have offset : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [m.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),
      show (104:UInt64).toNat = 104 by rfl]; omega
  have a := marketFrame t u _ _ (by omega) acc.2.2.1
  exact ⟨keepInput (keepInput margin aboveM m) (by omega) a,
    keepInput (keepInput market aboveA m) (by omega) a⟩

end Program.OwnerScratch
