import CashLedgerGate

namespace Program.CashVaultBuffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

/-! The vault lookup reuses the authority scratch frame. Each address
answer is a separate runtime input. Neither lookup may edit a record. -/
abbrev buf (s : SvmState) := s.stackSp-128
def args (s : SvmState) (d : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let t := t.writeU64 (p+80) 0x75615f746c756176
  let t := t.writeU16 (p+88) 0x6874
  let t := t.writeU16 (p+90) 0
  let t := pair t p 0 (p+80) 10
  let t := pair t p 16 (d+10) 2
  let t := pair t p 32 (p+90) 2
  pair t p 48 (d+77) 1

def more (t : SvmState) (p m d : Ptr) :=
  let t := pair t p 0 (p+80) 5
  let t := pair t p 48 (AccountView.keyPtr m) 32
  pair t p 64 (d+76) 1

def verify (a v m pid d : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 128
  storeU64 p 80 0x75615f746c756176
  storeU16 p 88 0x6874
  storeU16 p 90 0
  Owner.seed p 0 (p+80) 10
  Owner.seed p 16 (d+10) 2
  Owner.seed p 32 (p+90) 2
  Owner.seed p 48 (d+77) 1
  Govern.checkAddress a pid p 4 (p+96)
  Owner.seed p 0 (p+80) 5
  Owner.seed p 48 (AccountView.keyPtr m) 32
  Owner.seed p 64 (d+76) 1
  Govern.checkAddress v pid p 5 (p+96)

abbrev first (s : SvmState) (a pid d : Ptr) :=
  Govern.checkAddress a pid (buf s) 4 (buf s+96) (args s d)

abbrev last (s t : SvmState) (v m pid d : Ptr) :=
  Govern.checkAddress v pid (buf s) 5 (buf s+96) (more t (buf s) m d)

theorem steps (s u : SvmState) (a v m pid d : Ptr) :
    verify a v m pid d s = .ok () u ↔ ∃ t, first s a pid d = .ok () t ∧
      last s t v m pid d = .ok () u := by
  have eq : verify a v m pid d s =
      (Govern.checkAddress a pid (buf s) 4 (buf s+96) >>= fun _ =>
        (fun t => last s t v m pid d)) (args s d) := rfl
  rw [eq,bind_ok_iff,OwnerContext.one]

variable {s t : SvmState}

theorem writeHalf {p : Ptr} (h : Below s t p) (i : Ptr) (val : UInt16)
    (room : p.toNat+i.toNat+2 ≤ s.stackSp.toNat) : Below s (t.writeU16 (p+i) val) p := by
  have := s.stackSp.toNat_lt
  have addr : (p+i).toNat = p.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
  refine ⟨h.sp,?_⟩
  intro j hi
  rw [MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega)]
  exact h.keep j hi

theorem halfTrace (s : SvmState) (p : Ptr) (v : UInt16) :
    traceOf (s.writeU16 p v) = traceOf s := rfl

theorem init (space : 128 ≤ s.stackSp.toNat) (d : Ptr) :
    (buf s).toNat+128 = s.stackSp.toNat ∧ Below s (args s d) (buf s) ∧
    traceOf (args s d) = traceOf s := by
  let p := buf s
  have pos : p.toNat+128 = s.stackSp.toNat := by
    unfold p buf
    rw [u64_sub_toNat_noWrap (by exact space),show (128:Ptr).toNat = 128 by rfl];omega
  have start : Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have a := writeWord start 80 0x75615f746c756176 (by change p.toNat+80+8 ≤ _;omega)
  have b := writeHalf a 88 0x6874 (by change p.toNat+88+2 ≤ _;omega)
  have c := writeHalf b 90 0 (by change p.toNat+90+2 ≤ _;omega)
  have f0 := writePair c 0 (p+80) 10 (by change p.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (d+10) 2 (by change p.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (p+90) 2 (by change p.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (d+77) 1 (by change p.toNat+48+16 ≤ _;omega)
  exact ⟨pos,f3,by simp only [args,pairTrace,halfTrace,wordTrace];rfl⟩

theorem reuse (pos : (buf s).toNat+128 = s.stackSp.toNat) (h : Below s t (buf s))
    (quiet : traceOf t = traceOf s) (m d : Ptr) :
    Below s (more t (buf s) m d) (buf s) ∧ traceOf (more t (buf s) m d) = traceOf s := by
  have a := writePair h 0 (buf s+80) 5 (by change (buf s).toNat+0+16 ≤ _;omega)
  have b := writePair a 48 (AccountView.keyPtr m) 32 (by change (buf s).toNat+48+16 ≤ _;omega)
  have c := writePair b 64 (d+76) 1 (by change (buf s).toNat+64+16 ≤ _;omega)
  exact ⟨c,by simp only [more,pairTrace,quiet]⟩

end Program.CashVaultBuffer
