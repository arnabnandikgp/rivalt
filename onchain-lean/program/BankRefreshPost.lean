import BankRefresh

namespace Program.BankRefreshPost
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {d m st a b f r : Raw} {ev : Bytes} {profile : UInt8}
open BankTable BankRetain BankRegion GovernRoute BankRefreshFields

/-! The signed account positions differ between activation and refresh.
Bind the risk image to row three and the retained funding record to row
four on the six-account path only. -/
def Plain (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) :=
  ObserveMarkEntry.Linked s p xs len (ObserveMarkRoute.slots p xs 4 len) e lookup (row s p xs 0)
    (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4)

def Funded (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) :=
  ObserveFundedEntry.Linked s p xs len (ObserveMarkRoute.slots p xs 5 len) e lookup (row s p xs 0)
    (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4) (row s p xs 5)

def writes (count i : Nat) := i = 3 ∨ (count = 6 ∧ i = 4)

theorem clock (room : 40 ≤ s.stackSp.toNat) :
    (ObserveMarkRoute.ptr s).toNat+40 = s.stackSp.toNat := by
  rw [ObserveMarkRoute.ptr,u64_sub_toNat_noWrap (by exact room),show (40:Ptr).toNat = 40 by rfl]
  omega

theorem length (ms : m.data.length = 83) (ss : st.data.length = 51)
    (fs : f.data.length = 102) (sz : a.data.length = 243) (seq : UInt64) :
    (Observation.projected a m st f seq).data.length = a.data.length := by
  obtain ⟨_,lp,lt⟩ := ObserveProject.lengths ms ss fs
  rw [← ObserveProject.project ms ss fs sz]
  have one := length64 a.data 230 seq (by omega)
  have two := (overwrite (write64 a.data 230 seq) (ObserveProject.publication f) 79 (by omega)).1
  rw [(overwrite _ _ _ (by omega)).1,two,one]

theorem risk (admit : ObserveAccess.Readable e d m st (row s p xs 3) profile)
    (yes : Observation.refresh e ObserveFeed.oracle lookup m st (row s p xs 3) f = some (r,ev))
    (snap : BytesAt t (data p xs 3) r.data) : row t p xs 3 = r := by
  obtain ⟨ms,ss,sz⟩ := sizes admit
  obtain ⟨feed,_,seq,_,rfl,_⟩ := (ObserveRefresh.host ..).mp yes
  have size := length ms ss feed.1.2.2.2.2.1 sz seq
  exact congrArg (fun bs => {row s p xs 3 with data := bs})
    (BankActivePost.atRow snap (size.trans BankTable.size))

theorem retain (e : Env) (f a : Raw) (size : f.data.length = 283) (sz : a.data.length = 243)
    (count : read f.data 63 4 ≤ 32) : (Observation.retain e a f).data.length = f.data.length := by
  let now := encode 8 (e.clock.time % 2^64).toNat
  let k := 67 + 4*read f.data 63 4
  let v := field a 135 16 ++ field a 127 8 ++ now ++ field a 79 40
  let stamp := now ++ encode 8 e.clock.slot
  have lw : v.length = 72 := by simp [v,field,sz,now,width]
  have ls : stamp.length = 16 := by simp [stamp,now,width]
  have fit : k + 88 ≤ f.data.length := by unfold k;omega
  have len := (overwrite f.data v k (by omega)).1
  let ys := if e.clock.time ≤ RiskWire.signed a.data 205 8 then put f.data k v else f.data
  have ly : ys.length = f.data.length := by unfold ys;split <;> first | exact len | rfl
  exact (overwrite ys stamp (k+72) (by omega)).1.trans ly

def Result (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) (lookup : Derive) :=
  let m := row s p xs 1
  let st := row s p xs 2
  let a := row s p xs 3
  let f := row s p xs (xs.length-1)
  let r := row t p xs 3
  Preserved s t p xs len (writes xs.length) ∧ Updated m st a f r ∧
    (∃ ev, Observation.refresh e ObserveFeed.oracle lookup m st a f = some (r,ev) ∧
      traceOf t = traceOf (OwnerTriple.logged s [ev])) ∧
    (xs.length = 5 ∨ xs.length = 6) ∧
    (xs.length = 6 → row t p xs 4 = Observation.retain e r (row s p xs 4))

variable (tab : Table s p xs len) (room : 40 ≤ s.stackSp.toNat) (ok : Observe.entry p s = .ok () t)
include tab room ok

theorem plain (h : Plain s p xs len e lookup) : Result s t p xs len e lookup := by
  obtain ⟨r,ev,host,out⟩ := ObserveMarkEntry.committed h ok
  obtain ⟨admit,yes⟩ := (ObserveMarkEntry.host ..).mp host
  have readback := risk admit yes out.snap
  have sz := (sizes admit).2.2
  have n := h.count
  have last : xs.length-1 = 4 := by omega
  unfold Result
  dsimp only
  rw [readback,last]
  refine ⟨preserve tab ?_,checked admit yes,⟨ev,yes,out.trace⟩,.inl n,fun eq => by omega⟩
  intro k hi keep
  have f := keep 3 (by omega) (.inl rfl)
  rw [BankTable.size.symm.trans sz] at f
  exact out.frame k (by rw [clock room];exact hi) f

theorem funded (h : Funded s p xs len e lookup) : Result s t p xs len e lookup := by
  obtain ⟨r,ev,host,out⟩ := ObserveFundedEntry.committed h ok
  obtain ⟨admit,⟨fund,_⟩,yes⟩ := (ObserveFundedEntry.host ..).mp host
  have readback := risk admit yes out.risk
  have sz := (sizes admit).2.2
  have n := h.count
  have last : xs.length-1 = 5 := by omega
  simp only [Observation.funding,Bool.and_eq_true,GovernContract.record_iff,
    decide_eq_true_eq,and_assoc] at fund
  have fs := fund.1.2.2.1
  have size : r.data.length = 243 := by
    rw [← readback,BankTable.size]
    exact BankTable.size.symm.trans sz
  have len := retain e (row s p xs 4) r fs size fund.2.2.2
  unfold Result
  dsimp only
  rw [readback,last]
  refine ⟨preserve tab ?_,checked admit yes,⟨ev,yes,out.trace⟩,.inr n,fun _ => ?_⟩
  · intro k hi keep
    have snap := keep 3 (by omega) (.inl rfl)
    have retained := keep 4 (by omega) (.inr ⟨n,rfl⟩)
    rw [BankTable.size.symm.trans sz] at snap
    rw [BankTable.size.symm.trans fs] at retained
    exact out.frame k (by rw [clock room];exact hi) snap retained
  · exact congrArg (fun bs => {row s p xs 4 with data := bs})
      (BankActivePost.atRow out.record (len.trans BankTable.size))

theorem committed (h : Plain s p xs len e lookup ∨ Funded s p xs len e lookup) :
    Result s t p xs len e lookup :=
  h.elim (plain tab room ok) (funded tab room ok)

end Program.BankRefreshPost
