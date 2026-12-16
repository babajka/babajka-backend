/* eslint-disable no-console */

import mongoose from 'mongoose';

import config from 'config';

let connection = null;

export default (silent = false) => {
  const {
    mongodb: { url, options },
  } = config;
  mongoose.Promise = global.Promise;
  mongoose.connection.on('connected', () =>
    silent ? null : console.log(`Mongoose: connected to ${url}`)
  );
  mongoose.connection.on('error', err => console.error(`Mongoose: connection error: ${err}`));
  mongoose.connection.on('disconnected', () =>
    silent ? null : console.log('Mongoose: disconnected')
  );
  connection = mongoose
    .connect(url, {
      ...options,
      // Options below are to suppress deprecation warnings as described in
      // https://mongoosejs.com/docs/deprecations.html
      // Some deprecation warnings keep showing though (for an unknown reason).
      useNewUrlParser: true,
      useFindAndModify: false,
      // https://github.com/Automattic/mongoose/issues/2671
      // useCreateIndex: true, // - breaks `unique: true`
      useUnifiedTopology: true,
    })
    .then(async () => {
      if (process.env.NODE_ENV === 'testing') {
        await mongoose.connection.db.dropDatabase();
        console.log('mongoose: database was dropped (testing mode is set)');
      }
    });
  return connection;
};

// Test-only helper: used by `dropData()` in `utils/testing` so tests don't touch the DB before
// the connection is open and the testing-mode drop above has finished. The app itself doesn't
// need it (mongoose buffers queries until connected). Returns null if `connectDb` wasn't called.
export const waitForConnection = () => connection;
