import CollectSearch

namespace Program.CollectLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch

/-! The account count, cursor and key image are read after address
derivation. The only subsequent write marks the selected list index. -/
def derive (ctx seeds count : Ptr) : SolanaM Ptr := do
  let key ← stackAlloc 40
  Owner.check ((← tryFindProgramAddress seeds count (← loadU64 ctx 0) key (key+32)) == 0)
  return key

def select (ctx key : Ptr) : SolanaM Ptr := do
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start key n
  SolanaM.require (left > 0 && left <= n) 6027
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← Input.skipAccounts start i
  inputAddr acc 331

def withKey (ctx seeds count : Ptr) (rest : Ptr → SolanaM Ptr) : SolanaM Ptr := do
  let key ← stackAlloc 40
  Owner.check ((← tryFindProgramAddress seeds count (← loadU64 ctx 0) key (key+32)) == 0)
  rest key

theorem derived (ctx seeds count : Ptr) (rest : Ptr → SolanaM Ptr) :
    withKey ctx seeds count rest = (derive ctx seeds count >>= rest) := by
  simp only [withKey,derive,GovernRole.assoc,CreateInvoke.pureBind]

theorem split (ctx seeds count : Ptr) :
    Collect.lookup ctx seeds count = (derive ctx seeds count >>= select ctx) := by
  exact derived ctx seeds count (select ctx)

def mark (s : SvmState) (ctx i : Ptr) :=
  s.writeU64 (ctx+32) (s.readU64 (ctx+32) ||| (1 <<< i))

variable {s t : SvmState} {ctx seeds count q p n left : Ptr} {xs : List Raw} {k : Key}

theorem shift (old i : Ptr) (small : i.toNat < 64) (j : Nat) :
    (old ||| (1 <<< i)).toNat.testBit j = true ↔ old.toNat.testBit j ∨ j = i.toNat := by
  have low : 2^i.toNat < 2^64 := Nat.pow_lt_pow_right (by decide) small
  rw [UInt64.toNat_or,UInt64.toNat_shiftLeft,
    Nat.mod_eq_of_lt small,Nat.shiftLeft_eq,show (1:Ptr).toNat = 1 by rfl,
    Nat.one_mul,Nat.mod_eq_of_lt low,Nat.testBit_or,Nat.testBit_two_pow,
    Bool.or_eq_true,decide_eq_true_eq,eq_comm (a := j)]

theorem bit (s : SvmState) (ctx i : Ptr) (small : i.toNat < 64) (j : Nat) :
    ((mark s ctx i).readU64 (ctx+32)).toNat.testBit j = true ↔
      (s.readU64 (ctx+32)).toNat.testBit j ∨ j = i.toNat := by
  rw [mark,SvmState.readU64_writeU64_same]
  exact shift _ _ small j

theorem stable (s : SvmState) (i : Ptr) (below : ctx.toNat+40 ≤ 0x400000000) :
    Stable s (mark s ctx i) := by
  have pos : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  intro j hi
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

structure Readable (s : SvmState) (ctx q : Ptr) (xs : List Raw) (k : Key) : Prop where
  key : AccountImage.KeyAt s q k
  entries : Entries s (s.readU64 (ctx+152)) xs
  size : (s.readU64 (ctx+24)).toNat = xs.length
  bound : xs.length ≤ 64
  below : ctx.toNat+40 ≤ 0x400000000

theorem bindStep {op : SolanaM Ptr} {u v : SvmState} {a : Ptr} (h : op u = .ok a v)
    (rest : Ptr → SolanaM Ptr) : (op >>= rest) u = rest a v := by
  simp only [Bind.bind,SolanaM.bind,h]

theorem after (found : derive ctx seeds count s = .ok q t) :
    Collect.lookup ctx seeds count s = select ctx q t := by
  rw [split,bindStep found]

theorem selected (seek : Collect.seek p q n t = .ok left t)
    (size : t.readU64 (ctx+24) = n) (start : t.readU64 (ctx+152) = p)
    (bound : left.toNat ≤ n.toNat) :
    select ctx q t = if left = 0 then .err 6027 t else
      (Input.skipAccounts p (n-left) >>= fun acc => inputAddr acc 331) (mark t ctx (n-left)) := by
  have le : left ≤ n := UInt64.le_iff_toNat_le.mpr bound
  simp only [select,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,size,start,seek,le,decide_true,
    Bool.and_true,SolanaM.require,storeU64,rawStoreU64,mark]
  by_cases h : left = 0
  · rw [ite_eq_left h,h]; rfl
  · have pos : 0 < left := UInt64.lt_iff_toNat_lt.mpr
      (by rw [← UInt64.toNat_inj,UInt64.toNat_zero] at h;rw [UInt64.toNat_zero];omega)
    simp only [ite_eq_right h,decide_eq_true pos,ite_eq_left,SolanaM.pure]

theorem lookup (found : derive ctx seeds count s = .ok q t)
    (h : Readable t ctx q xs k) :
    match RiskWire.lookup xs k with
    | none => Collect.lookup ctx seeds count s = .err 6027 t
    | some x => ∃ (i addr : Ptr), i.toNat < xs.length ∧ xs[i.toNat]? = some x ∧ Entry t addr x ∧
        Collect.lookup ctx seeds count s = .ok addr (mark t ctx i) ∧
        ∀ j, ((mark t ctx i).readU64 (ctx+32)).toNat.testBit j = true ↔
          (t.readU64 (ctx+32)).toNat.testBit j ∨ j = i.toNat := by
  obtain ⟨left,hit,le,post⟩ := search xs h.key h.entries h.size
  have body := selected (ctx := ctx) hit rfl rfl le
  simp only [after found]
  cases eq : RiskWire.lookup xs k with
  | none =>
    rw [eq] at post
    have z : left = 0 := post
    exact body.trans (ite_eq_left z)
  | some x =>
    rw [eq] at post
    obtain ⟨nz,item,addr,entry,skip⟩ := post
    let i := t.readU64 (ctx+24)-left
    have index : i.toNat < xs.length := by
      unfold i
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le),h.size]
      have len := h.size
      omega
    refine ⟨i,addr,index,item,entry,?_,bit t ctx i (Nat.lt_of_lt_of_le index h.bound)⟩
    have pos : left ≠ 0 := by intro z;rw [z,UInt64.toNat_zero] at nz;omega
    rw [body,ite_eq_right pos]
    have step := skip _ (stable t i h.below)
    have check : inputAddr addr 331 (mark t ctx i) = .ok addr (mark t ctx i) :=
      inputAddr_ok (room := 331) entry.low entry.high _
    exact (bindStep step (fun acc => inputAddr acc 331)).trans check

end Program.CollectLookup
