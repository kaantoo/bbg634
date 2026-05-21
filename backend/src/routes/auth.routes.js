import { Router } from 'express';
import { enroll, login } from '../controllers/auth.controller.js';

export default Router()
  .post('/enroll', enroll)
  .post('/login', login);
