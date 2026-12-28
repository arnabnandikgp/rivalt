import CollectFundsEnd

namespace Program.CollectPoolLocator
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry CollectPrepare
open CollectFunding CollectPortfolioEnd
open CollectTable CollectSearch CollectVisit
open CollectLedgerFrame CollectFundsEnd

/-! An address is indexed by the key occupying that exact serialized
slot. Matching a record's bytes alone would not identify its address. -/
def Located (addr : Key → Ptr) (p : Ptr) : List Raw → Prop
  | [] => True
  | x::xs => addr x.account.key = AccountView.dataPtr p ∧ Located addr (following p x) xs

variable {s t u : SvmState} {ctx a r l : Ptr} {e : Env} {dir : RiskWire.Directory} {c : Context}
    {st out : Cross.Stage} {keys : RiskWire.Keys} {i total prior : Nat}
    {x : Row} {xs : List Row} {f : Custody.State}
variable {p n dest : Ptr} {pool : Raw} {addr : Key → Ptr} {entries : List Raw}
    {used : List Key} {k : Key}

theorem index (tab : Table s p entries) (atPtr : Located addr p entries)
    (item : entries[n.toNat]? = some pool)
    (op : LeanSVM.Input.skipAccounts p n s = .ok dest s) :
    addr pool.account.key = AccountView.dataPtr dest := by
  induction entries generalizing n p with
  | nil => simp at item
  | cons z zs ih =>
    by_cases zero : n = 0
    · subst n
      simp at item
      subst pool
      rw [LeanSVM.Input.skipAccounts,dite_eq_left rfl] at op
      cases op
      exact atPtr.1
    have pos : 0 < n.toNat := by
      rw [← UInt64.toNat_inj,UInt64.toNat_zero] at zero
      omega
    have step : n.toNat = (n-1).toNat+1 := by
      rw [UInt64.toNat_sub_of_le n 1 (UInt64.le_iff_toNat_le.mpr pos),
        show (1:Ptr).toNat = 1 by rfl];omega
    rw [step,List.getElem?_cons_succ] at item
    rw [CollectSearch.skip (CollectTable.entry tab.1 tab.2.1) (fun _ _ => rfl) zero] at op
    exact ih tab.2.2 atPtr.2 item op

theorem readCursor (v : View s ctx entries used) {m : Nat} (fr : GovernInput.Frame s t m) :
    t.readU64 (ctx+152) = s.readU64 (ctx+152) := by
  have lo := v.lo
  have hi := v.hi
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))

theorem resolve (v : View s ctx entries used) (atPtr : Located addr (s.readU64 (ctx+152)) entries)
    (room : 104 ≤ s.stackSp.toNat) (address : CollectShard.Derived s ctx p k)
    (sel : RiskWire.lookup entries k = some pool) (op : Collect.shard ctx p s = .ok dest u) :
    dest = addr k := by
  obtain ⟨first,fr⟩ := CollectShard.started s p (by omega)
  have depth := fr.level
  obtain ⟨w,call,key,fr2⟩ := CollectCall.returned (by omega) address
  have tab := CollectView.advance (CollectView.advance v fr) fr2
  have held := readCursor v (GovernInput.compose fr fr2)
  obtain ⟨left,hit,le,post⟩ := CollectSearch.search entries key (CollectTable.entries tab.tab) tab.size
  rw [sel] at post
  obtain ⟨nz,item,acc,entry,skip⟩ := post
  have whereAt := index tab.tab (by rw [held];exact atPtr) item (skip w (fun _ _ => rfl))
  have change := CollectView.marked tab (w.readU64 (ctx+24)-left)
  have stable := change.above tab.lo tab.hi
  have z : left ≠ 0 := by intro eq;rw [eq,UInt64.toNat_zero] at nz;omega
  have lookup : Collect.lookup ctx (CollectShard.buffer s) 3 (CollectShard.args s p) =
      .ok acc (CollectLookup.mark w ctx (w.readU64 (ctx+24)-left)) := by
    rw [CollectLookup.after call,CollectLookup.selected hit rfl rfl le,ite_eq_right z]
    exact (CollectLookup.bindStep (skip _ stable) (fun a => inputAddr a 331)).trans
      (inputAddr_ok (room := 331) entry.low entry.high _)
  rw [CollectShard.parts,CollectSequence.bind first,CollectSequence.bind lookup] at op
  rw [← (RiskWire.lookup_bound sel).2,whereAt]
  simp only [CollectShard.inspect,bind_ok_iff,pure_ok_iff] at op
  grind

/-- Bounds on the original account buffers. Only assigned keys need
a nonzero length. An 88-byte settlement record must be disjoint
from each other assigned data buffer. -/
structure Layout where
  ptr : Key → Ptr
  size : Key → Nat
  base : Nat
  low : ∀ k, 0 < size k → base ≤ (ptr k).toNat
  apart : ∀ k j, size k = 88 → 0 < size j → j ≠ k →
    (ptr j).toNat + size j ≤ (ptr k).toNat ∨ (ptr k).toNat+88 ≤ (ptr j).toNat

def Sized (d : Layout) (xs : List Raw) :=
  ∀ x ∈ xs, d.size x.account.key = x.data.length

def Data (d : Layout) (s : SvmState) (xs : List Raw) :=
  ∀ x ∈ xs, BytesAt s (d.ptr x.account.key) x.data

def replace (k : Key) (data : Bytes) (x : Raw) :=
  if x.account.key == k then {x with data} else x

variable {d : Layout} {data : Bytes}

theorem original (tab : Table s p entries) (atPtr : Located d.ptr p entries) :
    Data d s entries := by
  induction entries generalizing p with
  | nil => simp [Data]
  | cons z zs ih =>
    intro x mem
    rcases List.mem_cons.mp mem with rfl | rest
    · rw [atPtr.1]
      exact ⟨tab.1.bytes.fits,tab.1.bytes.data⟩
    · exact ih tab.2.2 atPtr.2 _ rest

theorem changed (atPtr : Located d.ptr p entries) (sizes : Sized d entries)
    (fits : d.size k = data.length) :
    Located d.ptr p (entries.map (replace k data)) ∧ Sized d (entries.map (replace k data)) := by
  induction entries generalizing p with
  | nil => exact ⟨trivial,by simp [Sized]⟩
  | cons z zs ih =>
    have len := sizes z (by simp)
    have tail : Sized d zs := fun x mem => sizes x (List.mem_cons_of_mem _ mem)
    obtain ⟨loc,sz⟩ := ih atPtr.2 tail
    have key : (replace k data z).account.key = z.account.key := by unfold replace;split <;> rfl
    have full : (replace k data z).data.length = z.data.length := by
      simp only [replace,beq_iff_eq]
      split
      · rename_i eq
        rw [eq] at len
        exact fits.symm.trans len
      · rfl
    rw [List.map_cons]
    refine ⟨⟨by rw [key,atPtr.1],?_⟩,?_⟩
    · unfold following at *
      rw [full]
      exact loc
    · intro x mem
      rcases List.mem_cons.mp mem with rfl | rest
      · rw [key,full,len]
      · exact sz x rest

theorem updated (im : Data d s entries) (sizes : Sized d entries)
    (len : d.size k = 88) (new : BytesAt t (d.ptr k) data)
    (keep : ∀ j : Ptr, d.base ≤ j.toNat →
      (j.toNat < (d.ptr k).toNat+48 ∨ (d.ptr k).toNat+88 ≤ j.toNat) → t.mem j = s.mem j) :
    Data d t (entries.map (replace k data)) := by
  intro y mem
  obtain ⟨x,hx,rfl⟩ := List.mem_map.mp mem
  simp only [replace,beq_iff_eq]
  split
  · rename_i eq
    rw [eq]
    exact new
  · rename_i ne
    apply CollectLogFrame.transport (im x hx)
    intro j ge lt
    have size := sizes x hx
    have pos : 0 < d.size x.account.key := by omega
    have apart := d.apart k x.account.key len pos ne
    exact keep j (Nat.le_trans (d.low _ pos) ge) (by omega)

end Program.CollectPoolLocator
