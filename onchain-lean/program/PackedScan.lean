import PackedWalk

namespace Program.PackedScan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Active)
open OrderRights (reserved)
open PackedRule (claim valid indices claims explains)
open PackedRead (scan active)
open PackedWalk (Bits Expected selectedRows fits)
variable {s t : SvmState} {p pos mask left count held i : Ptr} {ip page : Raw}
    {ids : List Nat} {j width : Nat}

/-- Contract of the live-row decoder. Absence of a successful return is
included, even when the row amount overflows before aggregation. -/
def Rows (s : SvmState) (p : Ptr) (page : Raw) :=
  ∀ i : Ptr, i.toNat < 16 → ∀ v t, active p i s = .ok v t ↔
    valid page i.toNat ∧ v.toNat = (claim page i.toNat).held ∧ t = s

structure End (s : SvmState) (pos : Ptr) (ip : Raw) : Prop where
  count : (s.readU32 (pos+145)).toNat = read ip.data 145 4
  held : s.readU64 (pos+137) = word ip 137

theorem last (h : End s pos ip) :
    scan p pos mask 0 count held s = .ok () t ↔ Expected page ip [] count held ∧ t = s := by
  rw [scan]
  simp only [dite_true,bind_ok_iff,loadU32_ok_iff,loadU64_ok_iff,require_ok_iff,
    Bool.and_eq_true,beq_iff_eq,Expected,List.length_nil,reserved,List.map_nil,List.sum_nil,
    Nat.add_zero]
  simp [and_assoc,h.held]
  rw [← UInt64.toNat_inj,UInt32.toNat_toUInt64,h.count,← UInt64.toNat_inj]

theorem used (rows : Rows s p page) (idx : i.toNat < 16) (limit : count.toNat < 16)
    (rest : Ptr → Ptr → SolanaM Unit)
    (ih : ∀ (c a : Ptr), c.toNat = count.toNat+1 →
      (rest c a s = .ok () t ↔ Expected page ip ids c a ∧ t = s)) :
    (do
      let v ← active p i
      SolanaM.require (v <= 0xffffffffffffffff-held) 6010
      rest (count+1) (held+v) : SolanaM Unit) s = .ok () t ↔
      Expected page ip (i.toNat::ids) count held ∧ t = s := by
  have inc : (count+1).toNat = count.toNat+1 :=
    u64_add_toNat_noWrap (by change count.toNat+1 < 2^64;omega)
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq]
  constructor
  · rintro ⟨v,u,read,w,⟨cap,rfl⟩,op⟩
    obtain ⟨ok,eq,rfl⟩ := (rows i idx _ _).mp read
    obtain ⟨paid,eq2⟩ := (ih _ _ inc).mp op
    exact ⟨(PackedWalk.progress ok eq limit cap).mpr paid,eq2⟩
  · rintro ⟨ok,eq⟩
    obtain ⟨good,small⟩ := PackedWalk.needed ok
    let v := UInt64.ofNat (claim page i.toNat).held
    have exactValue : v.toNat = (claim page i.toNat).held :=
      UInt64.toNat_ofNat'.trans (Nat.mod_eq_of_lt (by omega))
    have cap : v ≤ 0xffffffffffffffff-held := fits.mpr (by omega)
    exact ⟨v,s,(rows i idx _ _).mpr ⟨good,exactValue,rfl⟩,s,⟨cap,rfl⟩,
      (ih _ _ inc).mpr ⟨(PackedWalk.progress good exactValue limit cap).mp ok,eq⟩⟩

theorem scanIff (rows : Rows s p page) (endAt : End s pos ip)
    (size : left.toNat = width) (idx : j + width = 16)
    (cap : count.toNat ≤ j) (bits : Bits page mask j) :
    scan p pos mask left count held s = .ok () t ↔
      Expected page ip (selectedRows page j width) count held ∧ t = s := by
  induction width generalizing j left count mask held with
  | zero =>
    have zero : left = 0 := UInt64.toNat_inj.mp size
    rw [zero]
    simpa only [selectedRows,List.range'_zero,List.filter_nil] using
      (last (page := page) (p := p) (mask := mask) (count := count) (held := held) (t := t) endAt)
  | succ n ih =>
    have nz : left ≠ 0 := fun eq => by rw [eq,UInt64.toNat_zero] at size;omega
    have dec : (left-1).toNat = n := by
      rw [u64_sub_toNat_noWrap (by change 1 ≤ left.toNat;omega)]
      change left.toNat-1 = n;omega
    have next := PackedWalk.step bits
    have index : (16-left).toNat = j := by
      rw [u64_sub_toNat_noWrap (by change left.toNat ≤ 16;omega)]
      change 16-left.toNat = j;omega
    rw [scan,dite_eq_right nz,selectedRows,List.range'_succ]
    by_cases free : mask &&& 1 = 0
    · rw [List.filter_cons_of_neg ((PackedWalk.off bits).mp free),ite_eq_left (beq_iff_eq.mpr free)]
      exact ih dec (by omega) (by omega) next
    · have hit := Classical.byContradiction (mt (PackedWalk.off bits).mpr free)
      rw [List.filter_cons_of_pos hit,ite_eq_right (mt beq_iff_eq.mp free)]
      have step := used (t := t) (ip := ip) (held := held) (ids := selectedRows page (j+1) n)
        (i := 16-left) (count := count) rows (by omega) (by omega)
        (scan p pos (mask >>> 1) (left-1)) (fun c a inc => ih dec (by omega) (by omega) next)
      rw [index] at step
      exact step

theorem complete (rows : Rows s p page) (endAt : End s pos ip) (bits : mask.toNat = Active page) :
    scan p pos mask 16 0 0 s = .ok () t ↔
    (∀ j ∈ indices page, valid page j) ∧ explains ip (claims page) ∧ t = s := by
  have init : Bits page mask 0 := by intro n;rw [bits,Nat.zero_add]
  rw [scanIff rows endAt (width := 16) rfl rfl (by decide) init]
  simp only [Expected,selectedRows,indices,List.range_eq_range',explains,claims,List.length_map,
    UInt64.toNat_zero,Nat.zero_add,and_assoc]

end Program.PackedScan
