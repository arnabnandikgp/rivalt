import GovernCheck

namespace Program.GovernLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernCheck

/-! Address descriptor writes in the five freshly allocated frames.
The state lookup reuses the market frame and is handled separately. -/

theorem writeByte {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (off : Ptr) (v : UInt8) (room : buf.toNat + off.toNat + 1 ≤ s.stackSp.toNat) :
    Below s (t.writeU8 (buf+off) v) buf := by
  have := s.stackSp.toNat_lt
  have pos : (buf+off).toNat = buf.toNat + off.toNat := u64_add_toNat_noWrap (by omega)
  refine ⟨pre.sp,?_⟩
  intro x hi
  rw [MemBytes.writeU8_mem_outside _ _ _ _ (by intro h; have := congrArg UInt64.toNat h;omega)]
  exact pre.keep x hi

theorem byteTrace (s : SvmState) (p : Ptr) (v : UInt8) :
    traceOf (s.writeU8 p v) = traceOf s := rfl

def protocolArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-72
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+32) 0x676663
  let t := pair t buf 0 (buf+32) 3
  pair t buf 16 (AccountView.dataPtr p+9) 1

def protocolKey (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 72
  storeU64 buf 32 0x676663
  Owner.seed buf 0 (buf+32) 3
  Owner.seed buf 16 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 2 (buf+40)

def protocolResult (s : SvmState) (p pid : Ptr) :=
  target (protocolArgs s p) (s.stackSp-72) 2 pid 40

theorem protocol {s : SvmState} {p pid : Ptr} {a : Raw} {e : Env}
    (im : Image s p a) (space : 72 ≤ s.stackSp.toNat)
    (bind : Derives e a [[99,102,103]]
      (protocolResult s p pid)) :
    Spec s (protocolKey p pid s) 72
      (e.derive [[99,102,103]] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-72
  have top : buf.toNat + 72 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (72:Ptr).toNat = 72 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 32 0x676663 (by change buf.toNat+32+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+32) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+9) 1 (by change buf.toNat+16+16 ≤ _;omega)
  have quiet : traceOf (protocolArgs s p) = traceOf s := by
    simp only [protocolArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 2) (pid := pid) (off := 40) im f1
    (by change buf.toNat+40+32 ≤ _;omega) top quiet bind

def domainArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x6e69616d6f64
  let t := pair t buf 0 (buf+48) 6
  let t := pair t buf 16 (AccountView.dataPtr p+10) 2
  pair t buf 32 (AccountView.dataPtr p+9) 1

def domainKey (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6e69616d6f64
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr p+10) 2
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def domainResult (s : SvmState) (p pid : Ptr) :=
  target (domainArgs s p) (s.stackSp-88) 3 pid 56

theorem domain {s : SvmState} {p pid : Ptr} {a : Raw} {e : Env}
    (im : Image s p a) (space : 88 ≤ s.stackSp.toNat)
    (bind : Derives e a [[100,111,109,97,105,110],field a 10 2]
      (domainResult s p pid)) :
    Spec s (domainKey p pid s) 88
      (e.derive [[100,111,109,97,105,110],field a 10 2] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x6e69616d6f64 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (domainArgs s p) = traceOf s := by
    simp only [domainArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind

def marketArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x74656b72616d
  let t := pair t buf 0 (buf+48) 6
  let t := pair t buf 16 (AccountView.dataPtr p+42) 4
  pair t buf 32 (AccountView.dataPtr p+9) 1

def marketKey (p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr p+42) 4
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def marketResult (s : SvmState) (p pid : Ptr) :=
  target (marketArgs s p) (s.stackSp-88) 3 pid 56

theorem market {s : SvmState} {p pid : Ptr} {a : Raw} {e : Env}
    (im : Image s p a) (space : 88 ≤ s.stackSp.toNat)
    (bind : Derives e a [[109,97,114,107,101,116],field a 42 4]
      (marketResult s p pid)) :
    Spec s (marketKey p pid s) 88
      (e.derive [[109,97,114,107,101,116],field a 42 4] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x74656b72616d (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr p+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (marketArgs s p) = traceOf s := by
    simp only [marketArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind

def roleArgs (s : SvmState) (d p : Ptr) : SvmState :=
  let buf := s.stackSp-136
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+96) 0x656c6f72
  let t := pair t buf 0 (buf+96) 4
  let t := pair t buf 16 (AccountView.dataPtr d+10) 2
  let t := pair t buf 32 (AccountView.dataPtr p+74) 4
  let t := pair t buf 48 (AccountView.dataPtr p+78) 1
  let t := pair t buf 64 (AccountView.dataPtr p+42) 32
  pair t buf 80 (AccountView.dataPtr p+9) 1

def roleKey (d p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 136
  storeU64 buf 96 0x656c6f72
  Owner.seed buf 0 (buf+96) 4
  Owner.seed buf 16 (AccountView.dataPtr d+10) 2
  Owner.seed buf 32 (AccountView.dataPtr p+74) 4
  Owner.seed buf 48 (AccountView.dataPtr p+78) 1
  Owner.seed buf 64 (AccountView.dataPtr p+42) 32
  Owner.seed buf 80 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 6 (buf+104)

def roleResult (s : SvmState) (d p pid : Ptr) :=
  target (roleArgs s d p) (s.stackSp-136) 6 pid 104

theorem role {s : SvmState} {d p pid : Ptr} {a domainRaw : Raw} {e : Env}
    (im : Image s p a) (space : 136 ≤ s.stackSp.toNat)
    (bind : Derives e a [[114,111,108,101],field domainRaw 10 2,field a 74 4,[byte a 78],field a 42 32]
      (roleResult s d p pid)) :
    Spec s (roleKey d p pid s) 136
      (e.derive [[114,111,108,101],field domainRaw 10 2,field a 74 4,[byte a 78],field a 42 32] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-136
  have top : buf.toNat + 136 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (136:Ptr).toNat = 136 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 96 0x656c6f72 (by change buf.toNat+96+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+96) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr d+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+74) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (AccountView.dataPtr p+78) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have f4 := writePair f3 64 (AccountView.dataPtr p+42) 32 (by change buf.toNat+64+16 ≤ _;omega)
  have f5 := writePair f4 80 (AccountView.dataPtr p+9) 1 (by change buf.toNat+80+16 ≤ _;omega)
  have quiet : traceOf (roleArgs s d p) = traceOf s := by
    simp only [roleArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 6) (pid := pid) (off := 104) im f5
    (by change buf.toNat+104+32 ≤ _;omega) top quiet bind

def riskArgs (s : SvmState) (d m p : Ptr) : SvmState :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x616e735f6b736972
  let t := t.writeU8 (buf+72) 112
  let t := pair t buf 0 (buf+64) 9
  let t := pair t buf 16 (AccountView.dataPtr d+10) 2
  let t := pair t buf 32 (AccountView.dataPtr m+42) 4
  pair t buf 48 (AccountView.dataPtr p+9) 1

def riskKey (d m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  Owner.seed buf 0 (buf+64) 9
  Owner.seed buf 16 (AccountView.dataPtr d+10) 2
  Owner.seed buf 32 (AccountView.dataPtr m+42) 4
  Owner.seed buf 48 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 4 (buf+80)

def riskResult (s : SvmState) (d m p pid : Ptr) :=
  target (riskArgs s d m p) (s.stackSp-112) 4 pid 80

theorem risk {s : SvmState} {d m p pid : Ptr} {a domainRaw marketRaw : Raw} {e : Env}
    (im : Image s p a) (space : 112 ≤ s.stackSp.toNat)
    (bind : Derives e a [[114,105,115,107,95,115,110,97,112],field domainRaw 10 2,field marketRaw 42 4]
      (riskResult s d m p pid)) :
    Spec s (riskKey d m p pid s) 112
      (e.derive [[114,105,115,107,95,115,110,97,112],field domainRaw 10 2,field marketRaw 42 4] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (112:Ptr).toNat = 112 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 64 0x616e735f6b736972 (by change buf.toNat+64+8 ≤ _;omega)
  have full := writeByte name 72 112 (by change buf.toNat+72+1 ≤ _;omega)
  have f0 := writePair full 0 (buf+64) 9 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr d+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr m+42) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (AccountView.dataPtr p+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (riskArgs s d m p) = traceOf s := by
    simp only [riskArgs,pairTrace,byteTrace,wordTrace]
    rfl
  exact address (count := 4) (pid := pid) (off := 80) im f3
    (by change buf.toNat+80+32 ≤ _;omega) top quiet bind

end Program.GovernLookup
