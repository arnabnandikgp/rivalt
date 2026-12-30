import TickPriorPage
import CollectLookup

namespace Program.TickSelect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup

/-! Page lookup uses a larger input window and its own missing-account
error. The mark is written only after the search has succeeded. -/
def derivePage (ctx rec member : Ptr) : SolanaM (Ptr × Ptr) := do
  let buf ← stackAlloc 128
  storeU32 buf 80 0x6b636974
  Owner.seed buf 0 (buf+80) 4
  Owner.seed buf 16 (rec+75) 4
  Owner.seed buf 32 (member+1) 1
  Owner.seed buf 48 (rec+79) 2
  Owner.seed buf 64 (member+2) 8
  let pid ← loadU64 ctx 0
  Owner.check ((← tryFindProgramAddress buf 5 pid (buf+88) (buf+120)) == 0)
  return (buf,pid)

def findPage (ctx key : Ptr) : SolanaM Ptr := do
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start key n
  SolanaM.require (left > 0 && left <= n) 6022
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  inputAddr (← Input.skipAccounts start i) 4481

def header (rec member buf pid acc : Ptr) : SolanaM Ptr := do
  requireWritable acc 6028
  Govern.record acc pid 4393 0x8340c5cf9cc3b1ee 6021
  let a := AccountView.dataPtr acc
  SolanaM.require ((← loadU8 a 9) == (← loadU8 buf 120) &&
    (← loadU32 a 10) == (← loadU32 rec 75) &&
    (← loadU8 a 14) == (← loadU8 member 1) &&
    (← loadU16 a 15) == (← loadU16 rec 79) &&
    (← loadU64 a 17) == (← loadU64 member 2) && (← loadU64 a 25) == 1) 6021
  return a

theorem splitOp (ctx rec member : Ptr) :
    Tick.page ctx rec member = (derivePage ctx rec member >>= fun pair =>
      findPage ctx (pair.1+88) >>= header rec member pair.1 pair.2) := by
  simp only [derivePage,findPage,GovernRole.assoc,CreateInvoke.pureBind]
  rfl

variable {s t : SvmState} {ctx rec member buf pid q p n left : Ptr} {xs : List Raw} {k : Key}

theorem selected (seek : Collect.seek p q n t = .ok left t)
    (size : t.readU64 (ctx+24) = n) (start : t.readU64 (ctx+152) = p)
    (bound : left.toNat ≤ n.toNat) :
    findPage ctx q t = if left = 0 then .err 6022 t else
      (Input.skipAccounts p (n-left) >>= fun acc => inputAddr acc 4481) (mark t ctx (n-left)) := by
  have le : left ≤ n := UInt64.le_iff_toNat_le.mpr bound
  have count : loadU64 ctx 24 t = .ok n t := by rw [← size];rfl
  have first : loadU64 ctx 152 t = .ok p t := by rw [← start];rfl
  rw [findPage,CollectSequence.bind count,CollectSequence.bind first,CollectSequence.bind seek]
  by_cases h : left = 0
  · rw [ite_eq_left h,h]; rfl
  · have pos : 0 < left := UInt64.lt_iff_toNat_lt.mpr
      (by rw [← UInt64.toNat_inj,UInt64.toNat_zero] at h;rw [UInt64.toNat_zero];omega)
    rw [ite_eq_right h,decide_eq_true pos,decide_eq_true le]
    rfl

theorem page (found : derivePage ctx rec member s = .ok (buf,pid) t)
    (h : Readable t ctx (buf+88) xs k) :
    match RiskWire.lookup xs k with
    | none => Tick.page ctx rec member s = .err 6022 t
    | some x => ∃ (i addr : Ptr), i.toNat < xs.length ∧ xs[i.toNat]? = some x ∧ Entry t addr x ∧
        Input.skipAccounts (t.readU64 (ctx+152)) i t = .ok addr t ∧
        (addr.toNat+4481 < 2^64 →
          Tick.page ctx rec member s = header rec member buf pid addr (mark t ctx i)) ∧
        ∀ j, ((mark t ctx i).readU64 (ctx+32)).toNat.testBit j = true ↔
          (t.readU64 (ctx+32)).toNat.testBit j ∨ j = i.toNat := by
  obtain ⟨left,hit,le,post⟩ := search xs h.key h.entries h.size
  have body := selected (ctx := ctx) hit rfl rfl le
  rw [splitOp,CollectSequence.bind found]
  cases eq : RiskWire.lookup xs k with
  | none =>
    rw [eq] at post
    have z : left = 0 := post
    exact CollectSequence.refused (body.trans (ite_eq_left z)) _
  | some x =>
    rw [eq] at post
    obtain ⟨nz,item,addr,entry,skip⟩ := post
    let i := t.readU64 (ctx+24)-left
    have index : i.toNat < xs.length := by
      unfold i
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le),h.size]
      have len := h.size
      omega
    refine ⟨i,addr,index,item,entry,skip t (fun _ _ => rfl),?_,bit t ctx i (Nat.lt_of_lt_of_le index h.bound)⟩
    intro room
    have pos : left ≠ 0 := by intro z;rw [z,UInt64.toNat_zero] at nz;omega
    have step := skip _ (stable t i h.below)
    have check : inputAddr addr 4481 (mark t ctx i) = .ok addr (mark t ctx i) :=
      inputAddr_ok (room := 4481) entry.low room _
    have ok : findPage ctx (buf+88) t = .ok addr (mark t ctx i) := by
      rw [body,ite_eq_right pos]
      exact (bindStep step (fun acc => inputAddr acc 4481)).trans check
    exact CollectSequence.bind ok _

end Program.TickSelect
